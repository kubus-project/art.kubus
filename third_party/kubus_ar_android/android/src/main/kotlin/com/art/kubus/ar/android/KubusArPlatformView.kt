package com.art.kubus.ar.android

import android.app.Activity
import android.app.ActivityManager
import android.app.Application
import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.setViewTreeLifecycleOwner
import androidx.savedstate.SavedStateRegistryOwner
import androidx.savedstate.setViewTreeSavedStateRegistryOwner
import com.google.ar.core.Config
import com.google.ar.core.Frame
import com.google.ar.core.Plane
import com.google.ar.core.Pose
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import com.google.ar.core.exceptions.NotYetAvailableException
import dev.romainguy.kotlin.math.Quaternion
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import io.github.sceneview.AssetLoadState
import io.github.sceneview.SurfaceType
import io.github.sceneview.math.Rotation
import io.github.sceneview.math.Scale
import io.github.sceneview.math.Size
import io.github.sceneview.math.Position
import io.github.sceneview.core.splat.SplatCloud
import io.github.sceneview.core.splat.SplatParseException
import io.github.sceneview.loadSplatCloud
import io.github.sceneview.ar.ARSceneView
import io.github.sceneview.node.SplatNode as SplatNodeImpl
import io.github.sceneview.rememberOnGestureListener
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.io.IOException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.atomic.AtomicBoolean

private const val MODEL_NODE_LOAD_TIMEOUT_MS = 10 * 60 * 1000L

private data class SceneItem(
    val name: String,
    val anchor: com.google.ar.core.Anchor,
    val modelPath: String?,
    val primitive: Map<*, *>?,
    val splatCloud: SplatCloud?,
    val splatTransform: ArSplatPlacementTransform?,
    val scaleX: Float,
    val scaleY: Float,
    val scaleZ: Float,
    val localTransform: ArPlacementTransform,
    var pendingSplatResult: MethodChannel.Result? = null,
    var pendingModelResult: MethodChannel.Result? = null,
    val modelReplyGate: ModelNodeReplyGate = ModelNodeReplyGate(),
)

internal class KubusArPlatformView(
    private val activity: Activity,
    context: Context,
    messenger: BinaryMessenger,
    id: Int,
    private val creationArgs: Any?,
) : PlatformView, MethodChannel.MethodCallHandler, LifecycleOwner {
    private val channel = MethodChannel(messenger, "kubus_ar_android_$id")
    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val splatScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val frameCaptureExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val frameReplyGate = SpatialFrameReplyGate()
    private val pendingSplatResults = mutableSetOf<MethodChannel.Result>()
    private val modelLoadTimeouts = mutableMapOf<ModelNodeReplyGate, Runnable>()

    // A renderer that ran out of memory halfway keeps what it had already
    // reserved until the engine ends with this view. Trying again would only
    // reserve more, so this view takes no further scan.
    private var splatRendererExhausted = false
    private val destroyed = AtomicBoolean(false)
    private val lifecycleRegistry = LifecycleRegistry(this)
    private val placements = mutableStateListOf<SceneItem>()
    private val sceneVisible = mutableStateOf(false)
    private val hostView = ComposeView(context)
    private var latestSession: Session? = null
    private var latestFrame: Frame? = null
    private var pendingInitialization: MethodChannel.Result? = null
    private var lastTrackingPair: Pair<String, String?>? = null
    private val reportedPlanes = mutableSetOf<Plane>()
    private var debug = false
    private var enableTapRecognizer = true
    private var enablePlaneRenderer = true
    private var enableUpdateListener = true
    private var hostActivityResumed = true
    private var sessionManuallyPaused = false
    private var activityCallbacks: Application.ActivityLifecycleCallbacks? = null

    override val lifecycle: Lifecycle
        get() = lifecycleRegistry

    init {
        debug = (creationArgs as? Map<*, *>)?.get("debug") as? Boolean ?: false
        lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_CREATE)
        lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_START)
        lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_RESUME)
        hostView.setViewTreeLifecycleOwner(this)
        // Flutter hosts the view outside the activity's own content tree, so
        // Compose cannot find the owner of its saved state by itself.
        (activity as? SavedStateRegistryOwner)?.let(hostView::setViewTreeSavedStateRegistryOwner)
        hostView.setViewCompositionStrategy(
            ViewCompositionStrategy.DisposeOnViewTreeLifecycleDestroyed,
        )
        hostView.setContent {
            if (sceneVisible.value && !destroyed.get()) {
                ArCameraScene(
                    placements = placements,
                    planeRenderer = enablePlaneRenderer,
                    onSessionUpdated = ::onSessionUpdated,
                    onSessionFailure = ::onSessionFailure,
                    onTap = ::onTap,
                    onSplatNodeBuilt = ::completeSplatNode,
                    onSplatNodeFailed = ::failSplatNodeComposition,
                    onModelNodeAvailable = ::completeModelNode,
                    onModelNodeFailed = { item -> failModelNode(item) },
                    onModelNodeCompositionDisposed = ::cancelModelNodeAfterComposition,
                )
            }
        }
        channel.setMethodCallHandler(this)
        registerActivityLifecycleCallbacks()
    }

    override fun getView(): View = hostView

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (destroyed.get() && call.method != "dispose") {
            result.error("ar_session_disposed", "The AR session has ended.", null)
            return
        }
        try {
            when (call.method) {
                "init" -> initialize(call, result)
                "addArCoreNode" -> addNode(call, result)
                "addArCoreNodeWithAnchor" -> addNode(call, result)
                "updateAnchoredNode" -> updateNode(call, result)
                "removeARCoreNode" -> removeNode(call, result)
                "captureSpatialFrame" -> captureFrame(result)
                "pause" -> pause(result)
                "resume" -> resume(result)
                "dispose" -> {
                    shutdown()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (_: Throwable) {
            result.error("arcore_session_unavailable", "The AR session could not complete that action.", null)
        }
    }

    private fun initialize(call: MethodCall, result: MethodChannel.Result) {
        if (pendingInitialization != null) {
            result.error("ar_session_initializing", "The AR camera is still starting.", null)
            return
        }
        enableTapRecognizer = call.argument<Boolean>("enableTapRecognizer") ?: true
        enablePlaneRenderer = call.argument<Boolean>("enablePlaneRenderer") ?: true
        enableUpdateListener = call.argument<Boolean>("enableUpdateListener") ?: true
        pendingInitialization = result
        sceneVisible.value = true
    }

    private fun onSessionUpdated(session: Session, frame: Frame) {
        if (destroyed.get()) return
        latestSession = session
        latestFrame = frame

        val camera = frame.camera
        val state = camera.trackingState.name
        val reason = camera.trackingFailureReason.name.takeUnless { state == "TRACKING" }
        val trackingPair = state to reason
        if (trackingPair != lastTrackingPair) {
            lastTrackingPair = trackingPair
            // After an interruption the same floor counts as found again.
            if (state != "TRACKING") reportedPlanes.clear()
            emit("onTrackingStateChanged", mapOf("state" to state, "failureReason" to reason))
        }

        if (state == "TRACKING" && enableUpdateListener) {
            for (plane in frame.getUpdatedTrackables(Plane::class.java)) {
                if (plane.trackingState != TrackingState.TRACKING) continue
                if (!reportedPlanes.add(plane)) continue
                emit(
                    "onPlaneDetected",
                    mapOf(
                        "type" to plane.type.ordinal,
                        "centerPose" to poseMap(plane.centerPose),
                        "extentX" to plane.extentX,
                        "extentZ" to plane.extentZ,
                    ),
                )
            }
        }

        pendingInitialization?.let { pending ->
            pendingInitialization = null
            pending.success(null)
        }
    }

    private fun onSessionFailure(error: Any) {
        if (destroyed.get()) return
        latestFrame = null
        val failure = ArCoreSessionMapping.fromSceneViewFailureName(
            error.javaClass.simpleName,
        )
        val pending = pendingInitialization
        if (pending != null) {
            pendingInitialization = null
            pending.error(failure.code, failure.message, null)
        } else {
            emit("onSessionError", mapOf("code" to failure.code, "message" to failure.message))
        }
    }

    private fun onTap(x: Float, y: Float, tappedNode: Any?) {
        if (!enableTapRecognizer || tappedNode != null || destroyed.get()) return
        val frame = latestFrame ?: return
        val hits = try {
            frame.hitTest(x, y).mapNotNull { hit ->
                val plane = hit.trackable as? Plane ?: return@mapNotNull null
                if (plane.trackingState != TrackingState.TRACKING ||
                    !plane.isPoseInPolygon(hit.hitPose)
                ) return@mapNotNull null
                mapOf("distance" to hit.distance, "pose" to poseMap(hit.hitPose))
            }
        } catch (_: Exception) {
            emptyList()
        }
        emit("onPlaneTap", hits)
    }

    private fun addNode(call: MethodCall, result: MethodChannel.Result) {
        val session = latestSession
        if (session == null) {
            result.error("ar_session_not_ready", "The AR camera is not ready yet.", null)
            return
        }
        val args = call.arguments as? Map<*, *>
        if (args == null) {
            result.error("invalid_ar_node", "The AR object details are invalid.", null)
            return
        }
        val name = args["name"] as? String
        val splatPath = args["splatPath"] as? String
        if (!splatPath.isNullOrBlank()) {
            addSplatNode(args, splatPath, result)
            return
        }
        val modelPath = ((args["objectUrl"] as? String)
            ?: (args["object3DFileName"] as? String)
            )?.takeIf { it.isNotBlank() }
        val primitive = args["shape"] as? Map<*, *>
        if (name.isNullOrBlank() || (modelPath.isNullOrBlank() && primitive == null)) {
            result.error("invalid_ar_node", "The AR object details are incomplete.", null)
            return
        }
        val position = vector3(args["position"])
        val rotation = vector4(args["rotation"])
        val nodeScale = vector3(args["scale"], floatArrayOf(1f, 1f, 1f))
        val localTransform = ArPlacementTransform.parse(args)
        if (localTransform == null) {
            result.error("invalid_content_transform", "The AR object transform is invalid.", null)
            return
        }
        if ((position + rotation + nodeScale).any { !it.isFinite() } ||
            nodeScale.any { it <= 0f }
        ) {
            result.error("invalid_ar_transform", "The AR object transform is invalid.", null)
            return
        }
        val anchor = try {
            session.createAnchor(
                Pose(
                    floatArrayOf(position[0], position[1], position[2]),
                    floatArrayOf(rotation[0], rotation[1], rotation[2], rotation[3]),
                ),
            )
        } catch (_: Exception) {
            result.error("ar_anchor_unavailable", "The object could not be attached to this place.", null)
            return
        }
        val previous = placements.indexOfFirst { it.name == name }
        if (previous >= 0) removePlacement(placements[previous])
        // A later model placement also releases an earlier Gaussian cloud.
        placements.filter { it.splatCloud != null }.toList().forEach(::removePlacement)
        placements.add(
            SceneItem(
                name = name,
                anchor = anchor,
                modelPath = modelPath,
                primitive = primitive,
                splatCloud = null,
                splatTransform = null,
                scaleX = nodeScale[0],
                scaleY = nodeScale[1],
                scaleZ = nodeScale[2],
                localTransform = localTransform,
                pendingModelResult = if (modelPath != null) result else null,
            ),
        )
        if (modelPath == null) {
            result.success(null)
        } else {
            scheduleModelLoadTimeout(placements.last())
        }
    }

    private fun addSplatNode(
        args: Map<*, *>,
        splatPath: String,
        result: MethodChannel.Result,
    ) {
        val name = args["name"] as? String
        val format = args["splatFormat"] as? String
        if (name.isNullOrBlank() || format.isNullOrBlank()) {
            result.error("invalid_ar_node", "The scan details are incomplete.", null)
            return
        }
        val splatTransform = ArSplatPlacementTransform.parse(args)
        if (splatTransform == null) {
            result.error("invalid_content_transform", "The scan transform is invalid.", null)
            return
        }
        pendingSplatResults.add(result)
        if (splatRendererExhausted) {
            failSplatLoad(result, "memory")
            return
        }
        splatScope.launch {
            try {
                val header = withContext(Dispatchers.IO) {
                    SplatHeaderReader.read(File(splatPath), format)
                }
                val memoryManager =
                    activity.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
                if (memoryManager == null) {
                    failSplatLoad(result, "memory")
                    return@launch
                }
                val memoryInfo = ActivityManager.MemoryInfo()
                memoryManager.getMemoryInfo(memoryInfo)
                val runtime = Runtime.getRuntime()
                val javaHeapHeadroom = SplatMemoryBudget.javaHeapHeadroom(
                    runtime.maxMemory(),
                    runtime.totalMemory(),
                    runtime.freeMemory(),
                )
                if (!SplatMemoryBudget.hasHeadroom(
                        pointCount = header.pointCount,
                        fileBytes = header.fileBytes + header.unpackingBytes,
                        availableMemoryBytes = memoryInfo.availMem,
                        thresholdBytes = memoryInfo.threshold,
                        lowMemory = memoryInfo.lowMemory,
                        isLowRamDevice = memoryManager.isLowRamDevice,
                        freeJavaHeapBytes = javaHeapHeadroom,
                    )
                ) {
                    failSplatLoad(result, "memory")
                    return@launch
                }
                val cloud = loadSplatCloud(appContext, splatPath)
                if (cloud.count.toLong() != header.pointCount) {
                    throw SplatHeaderException("Decoded point count did not match the header")
                }
                if (destroyed.get()) throw CancellationException("AR view ended")
                addLoadedSplatNode(args, name, cloud, splatTransform, result)
            } catch (cancelled: CancellationException) {
                if (pendingSplatResults.remove(result)) {
                    result.error("splat_load_failed", "The scan could not be loaded.", mapOf("type" to "cancelled"))
                }
            } catch (error: SplatHeaderException) {
                failSplatLoad(result, "preflight")
            } catch (error: SplatParseException) {
                failSplatLoad(
                    result,
                    if (error.cause is OutOfMemoryError) "memory" else "parse",
                )
            } catch (error: IOException) {
                failSplatLoad(result, "read")
            } catch (error: OutOfMemoryError) {
                failSplatLoad(result, "memory")
            } catch (error: Exception) {
                failSplatLoad(result, "load")
            }
        }
    }

    private fun addLoadedSplatNode(
        args: Map<*, *>,
        name: String,
        cloud: SplatCloud,
        splatTransform: ArSplatPlacementTransform,
        result: MethodChannel.Result,
    ) {
        val session = latestSession
        if (session == null || destroyed.get()) {
            failSplatLoad(result, "session")
            return
        }
        val position = vector3(args["position"])
        val rotation = vector4(args["rotation"])
        val nodeScale = vector3(args["scale"], floatArrayOf(1f, 1f, 1f))
        val localTransform = ArPlacementTransform.parse(args)
        if (localTransform == null ||
            (position + rotation + nodeScale).any { !it.isFinite() } ||
            nodeScale.any { it <= 0f }
        ) {
            failSplatLoad(result, "transform")
            return
        }
        val anchor = try {
            session.createAnchor(
                Pose(
                    floatArrayOf(position[0], position[1], position[2]),
                    floatArrayOf(rotation[0], rotation[1], rotation[2], rotation[3]),
                ),
            )
        } catch (_: Exception) {
            failSplatLoad(result, "anchor")
            return
        }
        try {
            // SceneView eagerly keeps the decoded cloud in memory, so a new
            // native node can release the prior file-backed cloud now.
            placements.filter { it.splatCloud != null }.toList().forEach(::removePlacement)
            placements.indexOfFirst { it.name == name }
                .takeIf { it >= 0 }
                ?.let { index -> removePlacement(placements[index]) }
            placements.add(
                SceneItem(
                    name = name,
                    anchor = anchor,
                    modelPath = null,
                    primitive = null,
                    splatCloud = cloud,
                    splatTransform = splatTransform,
                    scaleX = nodeScale[0],
                    scaleY = nodeScale[1],
                    scaleZ = nodeScale[2],
                    localTransform = localTransform,
                    pendingSplatResult = result,
                ),
            )
        } catch (error: Exception) {
            anchor.detach()
            throw error
        } catch (error: OutOfMemoryError) {
            anchor.detach()
            throw error
        }
    }

    private fun completeSplatNode(item: SceneItem) {
        mainHandler.post {
            if (destroyed.get() || placements.none { it === item }) return@post
            val result = item.pendingSplatResult ?: return@post
            item.pendingSplatResult = null
            if (pendingSplatResults.remove(result)) result.success(null)
        }
    }

    private fun completeModelNode(item: SceneItem) {
        mainHandler.post {
            if (destroyed.get()) return@post
            val current = placements.firstOrNull {
                it.modelReplyGate === item.modelReplyGate
            } ?: return@post
            val pending = current.pendingModelResult ?: return@post
            if (current.modelReplyGate.claim(ModelNodeReply.AVAILABLE) == null) {
                return@post
            }
            current.pendingModelResult = null
            clearModelLoadTimeout(current.modelReplyGate)
            pending.success(null)
        }
    }

    private fun failModelNode(item: SceneItem, type: String = "load") {
        mainHandler.post {
            if (destroyed.get()) return@post
            val current = placements.firstOrNull {
                it.modelReplyGate === item.modelReplyGate
            } ?: return@post
            val pending = current.pendingModelResult ?: return@post
            if (current.modelReplyGate.claim(ModelNodeReply.FAILED) == null) {
                return@post
            }
            current.pendingModelResult = null
            clearModelLoadTimeout(current.modelReplyGate)
            removePlacement(current)
            pending.error(
                "model_load_failed",
                "The model could not be loaded.",
                mapOf("type" to type),
            )
        }
    }

    private fun cancelModelNode(item: SceneItem) {
        val pending = item.pendingModelResult ?: return
        if (item.modelReplyGate.claim(ModelNodeReply.CANCELLED) == null) return
        item.pendingModelResult = null
        clearModelLoadTimeout(item.modelReplyGate)
        pending.error(
            "model_load_failed",
            "The model could not be loaded.",
            mapOf("type" to "cancelled"),
        )
    }

    private fun cancelModelNodeAfterComposition(item: SceneItem) {
        mainHandler.post {
            if (destroyed.get()) return@post
            val current = placements.firstOrNull {
                it.modelReplyGate === item.modelReplyGate
            } ?: return@post
            if (current.pendingModelResult != null) removePlacement(current)
        }
    }

    private fun scheduleModelLoadTimeout(item: SceneItem) {
        val gate = item.modelReplyGate
        val timeout = Runnable { failModelNode(item) }
        modelLoadTimeouts[gate] = timeout
        mainHandler.postDelayed(timeout, MODEL_NODE_LOAD_TIMEOUT_MS)
    }

    private fun clearModelLoadTimeout(gate: ModelNodeReplyGate) {
        modelLoadTimeouts.remove(gate)?.let(mainHandler::removeCallbacks)
    }

    private fun failSplatNodeComposition(item: SceneItem, error: Throwable) {
        mainHandler.post {
            if (error is OutOfMemoryError) splatRendererExhausted = true
            if (destroyed.get() || placements.none { it === item }) return@post
            val result = item.pendingSplatResult ?: return@post
            item.pendingSplatResult = null
            val index = placements.indexOfFirst { it === item }
            if (index >= 0) placements.removeAt(index).anchor.detach()
            failSplatLoad(result, if (error is OutOfMemoryError) "memory" else "render")
        }
    }

    private fun failSplatLoad(result: MethodChannel.Result, type: String) {
        if (pendingSplatResults.remove(result)) {
            result.error(
                "splat_load_failed",
                "The scan could not be loaded.",
                mapOf("type" to type),
            )
        }
    }

    private fun updateNode(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments as? Map<*, *>
        val name = args?.get("name") as? String
        val index = placements.indexOfFirst { it.name == name }
        if (args == null || index < 0) {
            result.success(false)
            return
        }
        val current = placements[index]
        val position = (args["anchorPosition"] as? Map<*, *>)?.let(::vector3)
        val rotation = (args["anchorRotation"] as? Map<*, *>)?.let(::vector4)
        if ((position == null) != (rotation == null)) {
            result.error("invalid_anchor_pose", "Anchor position and rotation must be supplied together.", null)
            return
        }
        val localTransform = ArPlacementTransform.parse(args, current.localTransform)
        if (localTransform == null ||
            position?.any { !it.isFinite() } == true || rotation?.any { !it.isFinite() } == true
        ) {
            result.error("invalid_content_transform", "The AR object transform is invalid.", null)
            return
        }
        val anchor = if (position != null || rotation != null) {
            val session = latestSession
            if (session == null) {
                result.success(false)
                return
            }
            val oldPose = current.anchor.pose
            try {
                session.createAnchor(
                    Pose(
                        position ?: oldPose.translation,
                        rotation ?: oldPose.rotationQuaternion,
                    ),
                )
            } catch (_: Exception) {
                result.success(false)
                return
            }
        } else {
            current.anchor
        }
        placements[index] = current.copy(
            anchor = anchor,
            localTransform = localTransform,
        )
        if (anchor !== current.anchor) current.anchor.detach()
        result.success(true)
    }

    private fun removeNode(call: MethodCall, result: MethodChannel.Result) {
        val name = call.argument<String>("nodeName")
        val index = placements.indexOfFirst { it.name == name }
        if (index >= 0) {
            removePlacement(placements[index])
        }
        result.success(null)
    }

    private fun removePlacement(item: SceneItem) {
        if (!placements.remove(item)) return
        cancelModelNode(item)
        item.anchor.detach()
        item.pendingSplatResult?.let { pending ->
            item.pendingSplatResult = null
            failSplatLoad(pending, "cancelled")
        }
        emit("onNodeRemoved", mapOf("nodeName" to item.name))
    }

    private fun captureFrame(result: MethodChannel.Result) {
        val frame = latestFrame
        if (frame == null) {
            result.error("capture_frame_unavailable", "A tracked camera frame is not ready.", null)
            return
        }
        if (!frameReplyGate.register(result)) return
        try {
            val snapshot = SpatialFrameCapture.copy(frame)
            frameCaptureExecutor.execute {
                val encoded = runCatching { SpatialFrameCapture.encode(snapshot) }
                if (Thread.currentThread().isInterrupted) return@execute
                mainHandler.post {
                    if (destroyed.get() || !frameReplyGate.claim(result)) return@post
                    encoded.fold(
                        onSuccess = { result.success(it) },
                        onFailure = {
                            result.error(
                                "capture_frame_unavailable",
                                "A tracked camera frame could not be captured.",
                                null,
                            )
                        },
                    )
                }
            }
        } catch (_: NotYetAvailableException) {
            if (!destroyed.get() && frameReplyGate.claim(result)) {
                result.error("frame_not_yet_available", "Camera image is temporarily unavailable", null)
            }
        } catch (_: RejectedExecutionException) {
            if (!destroyed.get() && frameReplyGate.claim(result)) {
                result.error("capture_cancelled", "The frame capture worker is unavailable.", null)
            }
        } catch (_: OutOfMemoryError) {
            if (!destroyed.get() && frameReplyGate.claim(result)) {
                result.error("capture_frame_unavailable", "A tracked camera frame could not be captured.", null)
            }
        } catch (_: Exception) {
            if (!destroyed.get() && frameReplyGate.claim(result)) {
                result.error("capture_frame_unavailable", "A tracked camera frame could not be captured.", null)
            }
        }
    }

    private fun pause(result: MethodChannel.Result) {
        sessionManuallyPaused = true
        latestFrame = null
        cancelPendingModelNodes()
        if (lifecycleRegistry.currentState.isAtLeast(Lifecycle.State.RESUMED)) {
            lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_PAUSE)
        }
        result.success(null)
    }

    private fun resume(result: MethodChannel.Result) {
        sessionManuallyPaused = false
        if (hostActivityResumed) {
            if (lifecycleRegistry.currentState == Lifecycle.State.CREATED) {
                lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_START)
            }
            if (lifecycleRegistry.currentState.isAtLeast(Lifecycle.State.STARTED) &&
                !lifecycleRegistry.currentState.isAtLeast(Lifecycle.State.RESUMED)
            ) {
                lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_RESUME)
            }
        }
        result.success(null)
    }

    private fun registerActivityLifecycleCallbacks() {
        val callbacks = object : Application.ActivityLifecycleCallbacks {
            override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) = Unit
            override fun onActivityStarted(activity: Activity) = Unit
            override fun onActivityResumed(activity: Activity) {
                if (activity === this@KubusArPlatformView.activity) {
                    hostActivityResumed = true
                    if (lifecycleRegistry.currentState == Lifecycle.State.CREATED) {
                        lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_START)
                    }
                    if (!sessionManuallyPaused) {
                        lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_RESUME)
                    }
                }
            }
            override fun onActivityPaused(activity: Activity) {
                if (activity === this@KubusArPlatformView.activity) {
                    hostActivityResumed = false
                    cancelPendingModelNodes()
                    if (lifecycleRegistry.currentState.isAtLeast(Lifecycle.State.RESUMED)) {
                        lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_PAUSE)
                    }
                }
            }
            override fun onActivityStopped(activity: Activity) {
                if (activity === this@KubusArPlatformView.activity &&
                    lifecycleRegistry.currentState.isAtLeast(Lifecycle.State.STARTED)
                ) lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_STOP)
            }
            override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit
            override fun onActivityDestroyed(activity: Activity) {
                if (activity === this@KubusArPlatformView.activity) shutdown()
            }
        }
        activityCallbacks = callbacks
        activity.application.registerActivityLifecycleCallbacks(callbacks)
    }

    private fun shutdown() {
        if (!destroyed.compareAndSet(false, true)) return
        frameReplyGate.dispose().forEach { pending ->
            (pending as? MethodChannel.Result)?.error(
                "capture_cancelled",
                "The AR session ended before the frame was ready.",
                null,
            )
        }
        frameCaptureExecutor.shutdownNow()
        splatScope.cancel()
        pendingSplatResults.toList().forEach { result ->
            result.error("splat_load_failed", "The scan could not be loaded.", mapOf("type" to "cancelled"))
        }
        pendingSplatResults.clear()
        pendingInitialization?.let {
            pendingInitialization = null
            it.error("ar_session_disposed", "The AR session ended while it was starting.", null)
        }
        sceneVisible.value = false
        placements.toList().forEach { item ->
            cancelModelNode(item)
            item.anchor.detach()
        }
        placements.clear()
        modelLoadTimeouts.values.forEach { timeout ->
            mainHandler.removeCallbacks(timeout)
        }
        modelLoadTimeouts.clear()
        reportedPlanes.clear()
        latestFrame = null
        latestSession = null
        channel.setMethodCallHandler(null)
        activityCallbacks?.let {
            activity.application.unregisterActivityLifecycleCallbacks(it)
        }
        activityCallbacks = null
        if (lifecycleRegistry.currentState.isAtLeast(Lifecycle.State.RESUMED)) {
            lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_PAUSE)
        }
        if (lifecycleRegistry.currentState.isAtLeast(Lifecycle.State.STARTED)) {
            lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_STOP)
        }
        lifecycleRegistry.handleLifecycleEvent(Lifecycle.Event.ON_DESTROY)
    }

    override fun dispose() = shutdown()

    private fun cancelPendingModelNodes() {
        placements.filter { it.pendingModelResult != null }
            .toList()
            .forEach(::removePlacement)
    }

    private fun emit(method: String, arguments: Any?) {
        if (destroyed.get()) return
        mainHandler.post {
            if (!destroyed.get()) channel.invokeMethod(method, arguments)
        }
    }

    private fun poseMap(pose: Pose): Map<String, List<Float>> = mapOf(
        "translation" to pose.translation.toList(),
        "rotation" to pose.rotationQuaternion.toList(),
    )

    private fun vector3(value: Any?, fallback: FloatArray = floatArrayOf(0f, 0f, 0f)): FloatArray {
        val map = value as? Map<*, *> ?: return fallback
        return floatArrayOf(
            (map["x"] as? Number)?.toFloat() ?: fallback[0],
            (map["y"] as? Number)?.toFloat() ?: fallback[1],
            (map["z"] as? Number)?.toFloat() ?: fallback[2],
        )
    }

    private fun vector4(value: Any?): FloatArray {
        val map = value as? Map<*, *> ?: return floatArrayOf(0f, 0f, 0f, 1f)
        return floatArrayOf(
            (map["x"] as? Number)?.toFloat() ?: 0f,
            (map["y"] as? Number)?.toFloat() ?: 0f,
            (map["z"] as? Number)?.toFloat() ?: 0f,
            (map["w"] as? Number)?.toFloat() ?: 1f,
        )
    }

    private fun log(message: String) {
        if (debug) android.util.Log.d("KubusArAndroid", message)
    }
}

@Composable
private fun ArCameraScene(
    placements: List<SceneItem>,
    planeRenderer: Boolean,
    onSessionUpdated: (Session, Frame) -> Unit,
    onSessionFailure: (Any) -> Unit,
    onTap: (Float, Float, Any?) -> Unit,
    onSplatNodeBuilt: (SceneItem) -> Unit,
    onSplatNodeFailed: (SceneItem, Throwable) -> Unit,
    onModelNodeAvailable: (SceneItem) -> Unit,
    onModelNodeFailed: (SceneItem) -> Unit,
    onModelNodeCompositionDisposed: (SceneItem) -> Unit,
) {
    ARSceneView(
        modifier = Modifier.fillMaxSize(),
        // Flutter draws platform views through a texture. A SurfaceView has its
        // own window layer and would stay an empty hole there.
        surfaceType = SurfaceType.TextureSurface,
        planeRenderer = planeRenderer,
        sessionConfiguration = { session, config ->
            config.updateMode = Config.UpdateMode.LATEST_CAMERA_IMAGE
            config.planeFindingMode = Config.PlaneFindingMode.HORIZONTAL_AND_VERTICAL
            if (session.isDepthModeSupported(Config.DepthMode.AUTOMATIC)) {
                config.depthMode = Config.DepthMode.AUTOMATIC
            }
        },
        onSessionUpdated = onSessionUpdated,
        onSessionFailure = onSessionFailure,
        // The app asks for the camera and explains a missing ARCore in its own
        // words before this view exists.
        cameraPermissionOverlay = null,
        arCoreAvailabilityOverlay = null,
        onGestureListener = rememberOnGestureListener(
            onSingleTapConfirmed = { event, tappedNode ->
                onTap(event.x, event.y, tappedNode)
            },
        ),
    ) {
        placements.forEach { item ->
            key(item.name) {
                if (item.modelPath != null) {
                    DisposableEffect(item.modelReplyGate) {
                        onDispose { onModelNodeCompositionDisposed(item) }
                    }
                }
                AnchorNode(anchor = item.anchor) {
                    Node(
                        rotation = Rotation(
                            y = item.localTransform.localYawDegrees,
                        ),
                        scale = Scale(
                            item.scaleX * item.localTransform.localScale,
                            item.scaleY * item.localTransform.localScale,
                            item.scaleZ * item.localTransform.localScale,
                        ),
                    ) {
                        if (item.modelPath != null) {
                            ModelNode(
                                item.modelPath,
                                onState = { state ->
                                    when (state) {
                                        AssetLoadState.Loading -> Unit
                                        AssetLoadState.Available -> onModelNodeAvailable(item)
                                        is AssetLoadState.Failed -> onModelNodeFailed(item)
                                        else -> Unit
                                    }
                                },
                            )
                        } else if (item.splatCloud != null && item.splatTransform != null) {
                            val splatCloud = item.splatCloud
                            val transform = item.splatTransform
                            val splatNode = remember(item.name, splatCloud) {
                                var createdNode: SplatNodeImpl? = null
                                try {
                                    val recordedScale = transform.recordedScale
                                    val node = SplatNodeImpl(
                                        materialLoader = materialLoader,
                                        splatCloud = splatCloud,
                                        scaleToUnits = transform.fitMetres,
                                        centerOrigin = Position(
                                            transform.floorOrigin.x,
                                            transform.floorOrigin.y,
                                            transform.floorOrigin.z,
                                        ),
                                    )
                                    createdNode = node
                                    node.position = Position(
                                        transform.position.x,
                                        transform.position.y,
                                        transform.position.z,
                                    )
                                    node.quaternion = Quaternion(
                                        transform.orientation[0],
                                        transform.orientation[1],
                                        transform.orientation[2],
                                        transform.orientation[3],
                                    )
                                    // Without a recorded scale the node has fitted
                                    // itself to its metres: that size stays.
                                    if (recordedScale != null) {
                                        node.scale = Scale(
                                            recordedScale.x,
                                            recordedScale.y,
                                            recordedScale.z,
                                        )
                                    }
                                    node
                                } catch (error: OutOfMemoryError) {
                                    createdNode?.let { node ->
                                        try {
                                            node.destroy()
                                        } catch (_: Exception) {
                                            // The failed constructor is already being discarded.
                                        } catch (_: OutOfMemoryError) {
                                            // Preserve the original allocation failure.
                                        }
                                    }
                                    onSplatNodeFailed(item, error)
                                    null
                                } catch (error: Exception) {
                                    createdNode?.let { node ->
                                        try {
                                            node.destroy()
                                        } catch (_: Exception) {
                                            // Preserve the original construction failure.
                                        } catch (_: OutOfMemoryError) {
                                            // Preserve the original construction failure.
                                        }
                                    }
                                    onSplatNodeFailed(item, error)
                                    null
                                }
                            }
                            if (splatNode != null) {
                                // Construction completed before this effect is registered.
                                SideEffect { onSplatNodeBuilt(item) }
                                NodeLifecycle(splatNode, null)
                            }
                        } else {
                            val primitive = item.primitive
                            val kind = primitive?.get("kind") as? String
                            val material = (primitive?.get("materials") as? List<*>)
                                ?.firstOrNull() as? Map<*, *>
                            val rawColor = (material?.get("color") as? Number)?.toInt()
                            val color = rawColor?.let(::Color) ?: Color.Red
                            val metallic =
                                (material?.get("metallic") as? Number)?.toFloat() ?: 0f
                            when (kind) {
                                "sphere" -> SphereNode(
                                    radius = (primitive?.get("radius") as? Number)
                                        ?.toFloat() ?: 0.1f,
                                    color = color,
                                    metallic = metallic,
                                )
                                "cube" -> {
                                    val size = primitive?.get("size") as? Map<*, *>
                                    CubeNode(
                                        size = Size(
                                            (size?.get("x") as? Number)?.toFloat() ?: 0.1f,
                                            (size?.get("y") as? Number)?.toFloat() ?: 0.1f,
                                            (size?.get("z") as? Number)?.toFloat() ?: 0.1f,
                                        ),
                                        color = color,
                                        metallic = metallic,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
