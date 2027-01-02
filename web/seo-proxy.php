<?php

declare(strict_types=1);

const KUBUS_SEO_UPSTREAM_ORIGIN = 'https://api.kubus.site';
const KUBUS_TAKEOVER_CSP = "default-src 'none'; script-src 'self' 'wasm-unsafe-eval' https://accounts.google.com/gsi/client; style-src 'self' 'unsafe-inline'; img-src 'self' https: data: blob:; font-src 'self' data:; connect-src 'self' https: wss: blob:; media-src 'self' https: data: blob:; worker-src 'self' blob:; frame-src 'self' https://accounts.google.com; base-uri 'self'; form-action 'none'; frame-ancestors 'none'";

// Copy mirrors web/public_flutter_takeover.js exactly (the static gateway test checks parity). `app` is markup:
// the wordmark is bold italic wherever it is visible text (contract 1.10). Constants only, never user input.
const KUBUS_TAKEOVER_COPY = [
    'en' => [
        'pending' => 'Preparing the full interactive experience.',
        'failure' => 'Something went wrong',
        'retry' => 'Retry',
        'opening' => 'Opening art.kubus…',
        'app' => 'Open in art.<strong><em>kubus</em></strong>',
    ],
    'sl' => [
        'pending' => 'Pripravljamo celotno interaktivno izkušnjo.',
        'failure' => 'Nekaj je šlo narobe',
        'retry' => 'Poskusi znova',
        'opening' => 'Odpiram art.kubus…',
        'app' => 'Odpri v art.<strong><em>kubusu</em></strong>',
    ],
];

// The gateway's own error documents (6.2 gateway.*): [title, message] by status and locale.
const KUBUS_GATEWAY_ERRORS = [
    405 => [
        'en' => ['Method not allowed', 'This public document supports only GET and HEAD requests.'],
        'sl' => ['Metoda ni dovoljena', 'Ta javni dokument podpira samo zahteve GET in HEAD.'],
    ],
    400 => [
        'en' => ['Invalid request', 'The requested public address is malformed.'],
        'sl' => ['Neveljavna zahteva', 'Zahtevani javni naslov je napačno zapisan.'],
    ],
    404 => [
        'en' => ['Page not found', 'The requested public art page could not be found.'],
        'sl' => ['Stran ni najdena', 'Zahtevane javne strani z umetnostjo ni bilo mogoče najti.'],
    ],
    503 => [
        'en' => ['Public pages temporarily unavailable', 'Please try again shortly.'],
        'sl' => ['Javne strani so začasno nedosegljive', 'Poskusi znova čez nekaj trenutkov.'],
    ],
];

// The gateway error documents link to the public artworks hub of their locale (6.2 browse.artworks).
const KUBUS_GATEWAY_BROWSE = [
    'en' => ['/en/artworks', 'Browse artworks'],
    'sl' => ['/sl/umetnine', 'Razišči umetnine'],
];

// The WORLD HANDOFF section design. A byte-identical copy of the backend's takeoverStatusDesign.js (both repositories pin the same hash in a test);
// section-local tokens fall back to the document's own tokens, so it stays legible on a page without them.
const KUBUS_TAKEOVER_STATUS_CSS = '#flutter-takeover-status{--s-text:var(--color-text,#11181b);--s-muted:var(--color-muted,#465357);--s-accent:var(--color-accent,#00766a);--s-on:var(--color-on-accent,#ffffff);--s-rule:var(--color-border,#b9c2c1);--s-bg:var(--color-bg,#eaece7);--s-focus:var(--color-focus,#00766a)}'
    . '@media(prefers-color-scheme:dark){#flutter-takeover-status{--s-text:var(--color-text,#eaece7);--s-muted:var(--color-muted,#a3afb3);--s-accent:var(--color-accent,#4ecdc4);--s-on:var(--color-on-accent,#090c0e);--s-rule:var(--color-border,#344147);--s-bg:var(--color-bg,#090c0e);--s-focus:var(--color-focus,#4ecdc4)}}'
    . '#flutter-takeover-status{box-sizing:border-box;position:fixed;inset:auto 0 0;z-index:40;display:flex;align-items:center;gap:.625rem;min-height:calc(55px + env(safe-area-inset-bottom));padding:5px 12px calc(5px + env(safe-area-inset-bottom));border-top:1px solid var(--s-rule);background:var(--s-bg);color:var(--s-text);line-height:1.35}'
    . '#flutter-takeover-status[hidden]{display:none}'
    . 'html.kubus-takeover-capable #flutter-takeover-status[hidden][data-state=pending]{display:flex}'
    . '#flutter-takeover-status[data-state=slow]{color:var(--s-muted)}'
    . '#flutter-takeover-status[data-takeover-mark]{display:inline-flex;flex:none;align-items:center;justify-content:center;width:34px;height:40px;color:var(--s-text)}'
    . '#flutter-takeover-status[data-takeover-mark] svg{display:block;width:26px!important;height:auto!important;overflow:visible}'
    . '#flutter-takeover-status .takeover-head{flex:1 1 10rem;min-width:0}'
    . '#flutter-takeover-status [data-kubus-takeover-message]{display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:2;overflow:hidden;margin:0;color:var(--s-text);font-size:14px;font-weight:600;line-height:1.3;overflow-wrap:anywhere}'
    . '#flutter-takeover-status .takeover-actions{display:none;flex:0 1 auto;align-items:center;gap:.5rem;margin:0}'
    . '#flutter-takeover-status[data-state=failed] .takeover-actions{display:flex}'
    . '#flutter-takeover-status [data-kubus-takeover-refresh],#flutter-takeover-status [data-kubus-takeover-app]{display:inline-flex;align-items:center;justify-content:center;min-height:2.75rem;padding:.375rem .75rem;border:1px solid var(--s-text);border-radius:.25rem;background:transparent;color:var(--s-text);font:inherit;font-weight:600;line-height:1.2;text-align:center;text-decoration:none;cursor:pointer}'
    . '#flutter-takeover-status [data-kubus-takeover-app]{background:var(--s-accent);border-color:var(--s-accent);color:var(--s-on)}'
    . '#flutter-takeover-status [data-kubus-takeover-refresh]:disabled,#flutter-takeover-status [data-kubus-takeover-app][aria-disabled="true"]{border-style:dashed;background:transparent;color:var(--s-muted);cursor:not-allowed}'
    . '#flutter-takeover-status [data-kubus-takeover-refresh]:focus-visible,#flutter-takeover-status [data-kubus-takeover-app]:focus-visible{outline:3px solid var(--s-focus);outline-offset:2px}'
    . '#flutter-takeover-status[data-state=failed]{min-height:calc(108px + env(safe-area-inset-bottom));align-content:center;flex-wrap:wrap;row-gap:.375rem}'
    . '#flutter-takeover-status[data-state=failed] .takeover-head{flex:1 1 100%}'
    . '#flutter-takeover-status[data-state=failed] [data-kubus-takeover-message]{display:block;-webkit-line-clamp:unset;overflow:visible}'
    . '#flutter-takeover-status[data-state=failed] .takeover-actions{flex:1 1 100%;justify-content:flex-end}'
    . '#flutter-takeover-status[data-paused] [data-takeover-mark]{animation-play-state:paused!important}'
    . 'html.kubus-takeover-capable #public-document{padding-bottom:var(--kubus-takeover-band-height,calc(55px + env(safe-area-inset-bottom)))}'
    . 'html.kubus-takeover-capable #public-document:has(#flutter-takeover-status[data-state=failed]){padding-bottom:var(--kubus-takeover-band-height,calc(180px + env(safe-area-inset-bottom)))}'
    . '@media(max-width:420px){#flutter-takeover-status{gap:.375rem;padding-inline:8px}#flutter-takeover-status .takeover-actions{gap:.25rem}#flutter-takeover-status [data-kubus-takeover-refresh],#flutter-takeover-status [data-kubus-takeover-app]{padding-inline:.5rem;font-size:14px}}';

const KUBUS_TAKEOVER_STATUS_MARKUP = '<div id="flutter-takeover-status" data-kubus-takeover-status data-state="pending" data-locale="{{locale}}" data-loading-text="{{loading}}" data-failure-text="{{failure}}" data-refresh-label="{{retry}}" data-opening-text="{{opening}}" data-app-href="{{href}}" hidden><span data-takeover-mark data-kubus-squares data-member="app" data-solid aria-label="app.kubus"><svg class="kubus-squares__svg" viewBox="0 0 17 19.0526" style="width:17px;height:19.0526px" aria-hidden="true"><path data-role="ink" data-letter="a" d="M0 3.4641L1 4.0415L1 5.1962L0 4.6188Z"/><path data-role="ink" data-letter="a" d="M0 4.6188L1 5.1962L1 6.3509L0 5.7735Z"/><path data-role="ink" data-letter="a" d="M1 2.8868L2 3.4641L2 4.6188L1 4.0415Z"/><path data-role="ink" data-letter="a" d="M1 6.3509L2 6.9282L2 8.0829L1 7.5056Z"/><path data-role="ink" data-letter="a" d="M2 3.4641L3 4.0415L3 5.1962L2 4.6188Z"/><path data-role="ink" data-letter="a" d="M2 4.6188L3 5.1962L3 6.3509L2 5.7735Z"/><path data-role="ink" data-letter="a" d="M2 5.7735L3 6.3509L3 7.5056L2 6.9282Z"/><path data-role="ink" data-letter="a" d="M2 6.9282L3 7.5056L3 8.6603L2 8.0829Z"/><path data-role="ink" data-letter="p" d="M4 4.6188L5 5.1962L5 6.3509L4 5.7735Z"/><path data-role="ink" data-letter="p" d="M4 5.7735L5 6.3509L5 7.5056L4 6.9282Z"/><path data-role="ink" data-letter="p" d="M4 6.9282L5 7.5056L5 8.6603L4 8.0829Z"/><path data-role="ink" data-letter="p" d="M4 8.0829L5 8.6603L5 9.815L4 9.2376Z"/><path data-role="ink" data-letter="p" d="M4 9.2376L5 9.815L5 10.9697L4 10.3923Z"/><path data-role="ink" data-letter="p" d="M4 10.3923L5 10.9697L5 12.1244L4 11.547Z"/><path data-role="ink" data-letter="p" d="M5 5.1962L6 5.7735L6 6.9282L5 6.3509Z"/><path data-role="ink" data-letter="p" d="M5 8.6603L6 9.2376L6 10.3923L5 9.815Z"/><path data-role="ink" data-letter="p" d="M6 6.9282L7 7.5056L7 8.6603L6 8.0829Z"/><path data-role="ink" data-letter="p" d="M6 8.0829L7 8.6603L7 9.815L6 9.2376Z"/><path data-role="ink" data-letter="p" d="M6 9.2376L7 9.815L7 10.9697L6 10.3923Z"/><path data-role="ink" data-letter="p" d="M8 6.9282L9 7.5056L9 8.6603L8 8.0829Z"/><path data-role="ink" data-letter="p" d="M8 8.0829L9 8.6603L9 9.815L8 9.2376Z"/><path data-role="ink" data-letter="p" d="M8 9.2376L9 9.815L9 10.9697L8 10.3923Z"/><path data-role="ink" data-letter="p" d="M8 10.3923L9 10.9697L9 12.1244L8 11.547Z"/><path data-role="ink" data-letter="p" d="M8 11.547L9 12.1244L9 13.2791L8 12.7017Z"/><path data-role="ink" data-letter="p" d="M8 12.7017L9 13.2791L9 14.4338L8 13.8564Z"/><path data-role="ink" data-letter="p" d="M9 7.5056L10 8.0829L10 9.2376L9 8.6603Z"/><path data-role="ink" data-letter="p" d="M9 10.9697L10 11.547L10 12.7017L9 12.1244Z"/><path data-role="ink" data-letter="p" d="M10 9.2376L11 9.815L11 10.9697L10 10.3923Z"/><path data-role="ink" data-letter="p" d="M10 10.3923L11 10.9697L11 12.1244L10 11.547Z"/><path data-role="ink" data-letter="p" d="M10 11.547L11 12.1244L11 13.2791L10 12.7017Z"/><path data-role="dot" data-letter="." d="M12 12.7017L13 13.2791L13 14.4338L12 13.8564Z"/><path data-role="ink" data-letter="k" d="M14 8.0829L15 8.6603L15 9.815L14 9.2376Z"/><path data-role="ink" data-letter="k" d="M14 9.2376L15 9.815L15 10.9697L14 10.3923Z"/><path data-role="ink" data-letter="k" d="M14 10.3923L15 10.9697L15 12.1244L14 11.547Z"/><path data-role="ink" data-letter="k" d="M14 11.547L15 12.1244L15 13.2791L14 12.7017Z"/><path data-role="ink" data-letter="k" d="M14 12.7017L15 13.2791L15 14.4338L14 13.8564Z"/><path data-role="ink" data-letter="k" d="M14 13.8564L15 14.4338L15 15.5885L14 15.0111Z"/><path data-role="ink" data-letter="k" d="M15 12.1244L16 12.7017L16 13.8564L15 13.2791Z"/><path data-role="ink" data-letter="k" d="M16 11.547L17 12.1244L17 13.2791L16 12.7017Z"/><path data-role="kubus" data-letter="k" d="M16 15.0111L17 15.5885L17 16.7432L16 16.1658Z"/></svg><span class="kubus-squares__label">app.kubus</span></span><span class="takeover-head"><span data-kubus-takeover-message role="status" aria-live="polite" aria-atomic="true">{{message}}</span></span><span class="takeover-actions" data-kubus-takeover-actions style="display:none"><button type="button" data-kubus-takeover-refresh>{{retry}}</button><a data-kubus-takeover-app href="{{href}}" rel="nofollow">{{appLabel}}</a></span></div>';

// The locale of a request comes from its path, as on every public document (`/sl/...` is Slovene).
function gatewayLocale(): string
{
    $requestTarget = (string) ($_SERVER['REQUEST_URI'] ?? '/');

    return preg_match('#^/sl(?:[/?]|$)#', $requestTarget) === 1 ? 'sl' : 'en';
}

function sendGatewayError(int $status): void
{
    $locale = gatewayLocale();
    [$title, $message] = KUBUS_GATEWAY_ERRORS[$status][$locale];
    [$browsePath, $browseLabel] = KUBUS_GATEWAY_BROWSE[$locale];
    http_response_code($status);
    header('Content-Type: text/html; charset=utf-8');
    header('Cache-Control: no-store, max-age=0');
    header('X-Robots-Tag: noindex, follow');
    header("Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'");

    $safeTitle = htmlspecialchars($title, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
    $safeMessage = htmlspecialchars($message, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
    echo '<!doctype html><html lang="' . $locale . '"><head><meta charset="utf-8">';
    echo '<meta name="viewport" content="width=device-width,initial-scale=1">';
    echo '<meta name="robots" content="noindex, follow">';
    echo '<title>' . $safeTitle . ' | art.kubus</title>';
    echo '<style>'
        . ':root{color-scheme:light dark;--k-ground:#EAECE7;--k-fg:#11181B;--k-secondary:#465357;--k-active:#1F5FD0;--k-member-app:#92278F}'
        . '@media(prefers-color-scheme:dark){:root{--k-ground:#090C0E;--k-fg:#EAECE7;--k-secondary:#A3AFB3;--k-active:#3F83FF;--k-member-app:#C77DD0}}'
        . 'body{--k-gutter:40px;margin:0;background:var(--k-ground);color:var(--k-fg);font:400 17px/1.45 system-ui,sans-serif}'
        . 'main{box-sizing:border-box;max-width:calc(78rem + 2 * var(--k-gutter));padding:55px var(--k-gutter) 89px}'
        . 'h1{margin:0;font:800 clamp(34px,4.2vw,55px)/1.05 system-ui,sans-serif}'
        . 'p{margin:21px 0 0;max-width:60ch;color:var(--k-secondary);font-size:21px}'
        . 'p+p{margin-top:55px;font-size:17px}'
        . 'a{position:relative;display:inline-flex;align-items:center;min-height:44px;padding-inline-start:21px;color:var(--k-fg);font-weight:600;text-underline-offset:5px}'
        . 'a::before{content:"";position:absolute;inset-inline-start:0;top:calc(50% - 8px);width:9px;height:10.4px;background:var(--k-member-app);transform:skewY(30deg);transform-origin:0 0}'
        . 'a:hover{text-decoration-thickness:2px}'
        . 'a:hover::before,a:focus-visible::before{transform:translate(3px,-3px) skewY(30deg)}'
        . 'a:focus-visible{outline:2px solid var(--k-active);outline-offset:6px}'
        . '@media(max-width:760px){body{--k-gutter:21px}main{padding-block:34px 55px}h1{font-size:34px}p+p{margin-top:34px}}'
        . '</style></head><body>';
    echo '<main><h1>' . $safeTitle . '</h1><p>' . $safeMessage . '</p>';
    echo '<p><a href="' . $browsePath . '">' . htmlspecialchars($browseLabel, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8') . '</a></p></main></body></html>';
    exit;
}

function isPublicSeoPath(string $path): bool
{
    if (preg_match('/[\x00-\x1F\x7F\\\\]/', $path) === 1) {
        return false;
    }

    if (preg_match('#^/(?:robots\.txt|sitemap\.xml|sitemaps/[^/]+\.xml)$#', $path) === 1) {
        return true;
    }

    if (preg_match('#^/(?:en|sl)(?:/.*)?$#', $path) === 1) {
        return true;
    }

    return preg_match(
        '#^/(?:a|u|e|x|p|c|n|m|i|artwork|artworks|profile|profiles|user|users|post|posts|event|events|exhibition|exhibitions|collection|collections|nft|nfts|collectible|collectibles|marker|markers|art-marker|art-markers)/[^/]+/?$#',
        $path,
    ) === 1;
}

function takeoverTargetForPath(string $path): ?array
{
    if (preg_match('#^/(en|sl)/([^/]+)/([^/]+)/?$#', $path, $matches) !== 1) {
        return null;
    }

    $segments = [
        'en' => [
            'artworks' => 'artwork',
            'profiles' => 'profile',
            'events' => 'event',
            'exhibitions' => 'exhibition',
            'posts' => 'post',
            'collections' => 'collection',
            'institutions' => 'institution',
            'map' => 'marker',
        ],
        'sl' => [
            'umetnine' => 'artwork',
            'profili' => 'profile',
            'dogodki' => 'event',
            'razstave' => 'exhibition',
            'objave' => 'post',
            'zbirke' => 'collection',
            'institucije' => 'institution',
            'zemljevid' => 'marker',
        ],
    ];

    $locale = $matches[1];
    $segment = $matches[2];
    $type = $segments[$locale][$segment] ?? null;
    if (!is_string($type)) {
        return null;
    }

    $id = rawurldecode($matches[3]);
    if ($id === '' || strlen($id) > 255 || preg_match('/[\x00-\x1F\x7F<>]/', $id) === 1) {
        return null;
    }

    return [
        'type' => $type,
        'id' => $id,
        'path' => rtrim($path, '/'),
        'locale' => $locale,
        // Ruling 55: the entity's app address, with the locale's own segment (the path segment already is one). The id is
        // encoded as the backend encodes it (encodeURIComponent of the trimmed id): ! ' ( ) * are left as they are.
        'app' => '/app/' . $locale . '/' . $segment . '/' . strtr(rawurlencode(trim($id)), ['%21' => '!', '%27' => "'", '%28' => '(', '%29' => ')', '%2A' => '*']),
    ];
}

// The backend's escapeHtml writes an apostrophe as &#39;, where htmlspecialchars writes &#039;. The panel must be the backend's
// bytes (ruling 64), so the gateway writes the backend's form.
function takeoverEscape(string $value): string
{
    return str_replace('&#039;', '&#39;', htmlspecialchars($value, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8'));
}

/**
 * Inline loading section for the PHP gateway path. The backend renders the same markup and
 * attribute names (web/public_flutter_takeover.js reads them), so the two paths behave alike.
 * Fresh visits keep it hidden until the page's own app link is tapped.
 */
// Pending: the message and the globe only. The actions (Retry, Open in art.kubus) stay hidden until the section
// fails, so the pending panel has no link (contract 7.2). The inline display rule keeps them hidden before the script runs.
function takeoverStatusMarkup(string $locale, string $appPath): string
{
    $copy = KUBUS_TAKEOVER_COPY[$locale];
    $href = takeoverEscape($appPath);

    if (defined('KUBUS_TAKEOVER_STATUS_MARKUP')) {
        return strtr(KUBUS_TAKEOVER_STATUS_MARKUP, [
            '{{locale}}' => takeoverEscape($locale),
            '{{loading}}' => takeoverEscape($copy['pending']),
            '{{failure}}' => takeoverEscape($copy['failure']),
            '{{retry}}' => takeoverEscape($copy['retry']),
            '{{opening}}' => takeoverEscape($copy['opening']),
            '{{href}}' => $href,
            '{{message}}' => takeoverEscape($copy['pending']),
            '{{appLabel}}' => $copy['app'],
        ]);
    }

    return '<div id="flutter-takeover-status" data-kubus-takeover-status data-state="pending" data-locale="' . takeoverEscape($locale) . '"'
        . ' data-loading-text="' . takeoverEscape($copy['pending']) . '" data-failure-text="' . takeoverEscape($copy['failure']) . '"'
        . ' data-refresh-label="' . takeoverEscape($copy['retry']) . '"'
        . ' data-opening-text="' . takeoverEscape($copy['opening']) . '"'
        . ' data-app-href="' . $href . '" hidden>'
        . KUBUS_TAKEOVER_GLOBE_SVG
        . '<span class="takeover-head">'
        . '<span data-kubus-takeover-message role="status" aria-live="polite" aria-atomic="true">' . takeoverEscape($copy['pending']) . '</span>'
        . '</span>'
        . '<span class="takeover-trace" aria-hidden="true"></span>'
        . '<span class="takeover-actions" data-kubus-takeover-actions style="display:none">'
        . '<button type="button" data-kubus-takeover-refresh>' . takeoverEscape($copy['retry']) . '</button>'
        . '<a data-kubus-takeover-app href="' . $href . '" rel="nofollow">' . $copy['app'] . '</a>'
        . '</span></div>';
}

function injectTakeoverShell(string $html, array $target): ?string
{
    if (stripos($html, 'id="flutter-host"') !== false || stripos($html, "id='flutter-host'") !== false) {
        return $html;
    }
    if (stripos($html, '</head>') === false || stripos($html, '<body') === false || stripos($html, '</body>') === false) {
        return null;
    }

    $locale = (string) ($target['locale'] ?? '');
    if (!in_array($locale, ['en', 'sl'], true)) {
        return null;
    }

    // Server entity pages warm main.dart.js only through the ordered, low-priority idle prefetch.
    $html = preg_replace(
        '~<link\b(?=[^>]*\brel=["\']preload["\'])(?=[^>]*\bas=["\']script["\'])(?=[^>]*\bhref=["\'](?:/)?main\.dart\.js(?:[?#][^"\']*)?["\'])[^>]*>~i',
        '',
        $html,
        1
    );
    if (!is_string($html)) {
        return null;
    }

    // The host carries the backend's bytes too (escapeHtml): takeoverEscape writes the apostrophe as &#39;.
    $type = takeoverEscape((string) $target['type']);
    $id = takeoverEscape((string) $target['id']);
    $path = takeoverEscape((string) $target['path']);
    $needsStatus = stripos($html, 'data-kubus-takeover-status') === false;
    $familyAssets = '';
    if ($needsStatus && defined('KUBUS_TAKEOVER_STATUS_MARKUP')) {
        foreach ([
            ['/family/kubus-squares.css', '<link rel="stylesheet" href="/family/kubus-squares.css">'],
            ['/family/tokens-member-colours.css', '<link rel="stylesheet" href="/family/tokens-member-colours.css">'],
            ['/family/kubus-squares-seed.js', '<script src="/family/kubus-squares-seed.js"></script>'],
            ['/family/ssr-family-init.js', '<script type="module" src="/family/ssr-family-init.js"></script>'],
        ] as [$assetPath, $tag]) {
            if (stripos($html, $assetPath) === false) {
                $familyAssets .= $tag;
            }
        }
    }
    $takeoverStyle = '<base href="/"><style id="kubus-takeover-edge-style">#flutter-takeover-status{font-size:16px}#public-document{display:flex;flex-direction:column;flex:1 0 auto}#flutter-host{position:fixed;inset:0;width:100%;height:100%;z-index:1000;visibility:visible;opacity:1;pointer-events:none;background:inherit}#public-document{position:relative;z-index:1001;min-height:100vh;background:inherit;opacity:1;transition:opacity 200ms ease}html.kubus-takeover-active #flutter-host{pointer-events:auto}html.kubus-takeover-active #public-document{opacity:0;pointer-events:none}html.kubus-takeover-complete #public-document{visibility:hidden}@media(prefers-reduced-motion:reduce){#public-document{transition-duration:.01ms!important}}' . KUBUS_TAKEOVER_STATUS_CSS . '</style>';
    // The capability handshake reserves the fixed band's page space before first paint and keeps fresh visits silent.
    // It is emitted once; a page that already carries it keeps its own tag.
    $capabilityScript = stripos($html, 'takeover_capability.js') === false
        ? '<script src="/takeover_capability.js"></script>'
        : '';
    $html = preg_replace('/<\/head>/i', $takeoverStyle . $capabilityScript . $familyAssets . '</head>', $html, 1);
    if (!is_string($html)) {
        return null;
    }

    // Decided before the wrapper and host exist: a page that already carries a status section gets no second one.
    $documentOpen = '<div id="public-document">';
    $html = preg_replace('/(<body\b[^>]*>)/i', '$1' . $documentOpen, $html, 1);
    if (!is_string($html)) {
        return null;
    }

    if ($needsStatus) {
        // Same placement as the backend: after the first header of the public document, else first child.
        $insertAt = stripos($html, $documentOpen);
        if ($insertAt === false) {
            return null;
        }
        $insertAt += strlen($documentOpen);
        $headerEnd = stripos($html, '</header>', $insertAt);
        if ($headerEnd !== false) {
            $insertAt = $headerEnd + strlen('</header>');
        }
        $html = substr($html, 0, $insertAt) . takeoverStatusMarkup($locale, (string) ($target['app'] ?? '')) . substr($html, $insertAt);
    }

    $bootstrap = '</div><div id="flutter-host" aria-hidden="true" inert data-entity-type="' . $type . '" data-entity-id="' . $id . '" data-entity-path="' . $path . '" data-locale="' . takeoverEscape($locale) . '"></div>'
        . '<script src="/public_flutter_takeover.js" defer></script>'
        . '<script src="/flutter_bootstrap.js" defer></script>';
    $html = preg_replace('/<\/body>/i', $bootstrap . '</body>', $html, 1);

    return is_string($html) ? $html : null;
}

/**
 * Deployment revision identity.
 *
 * CI writes kubus-web-revision.txt into the immutable web artifact so a
 * deployed release can be matched against the exact tested commit. The value is
 * a commit SHA only - never a path, credential or host detail. When the file is
 * absent the header is omitted entirely rather than reporting a guessed or
 * stale revision.
 */
function webRevision(): ?string
{
    static $cached = false;
    static $value = null;

    if ($cached) {
        return $value;
    }
    $cached = true;

    $path = __DIR__ . '/kubus-web-revision.txt';
    if (!is_readable($path)) {
        return $value;
    }
    $raw = @file_get_contents($path);
    if (!is_string($raw)) {
        return $value;
    }
    $raw = trim($raw);
    if (preg_match('/^[0-9a-f]{7,64}$/i', $raw) !== 1) {
        return $value;
    }

    $value = $raw;
    return $value;
}

function appendForwardHeader(array &$headers, string $serverKey, string $headerName): void
{
    $value = $_SERVER[$serverKey] ?? null;
    if (!is_string($value) || $value === '' || strlen($value) > 2048) {
        return;
    }
    if (preg_match('/[\x00-\x1F\x7F]/', $value) === 1) {
        return;
    }
    $headers[] = $headerName . ': ' . $value;
}

$method = strtoupper((string) ($_SERVER['REQUEST_METHOD'] ?? 'GET'));
if ($method !== 'GET' && $method !== 'HEAD') {
    header('Allow: GET, HEAD');
    sendGatewayError(405);
}

$requestTarget = (string) ($_SERVER['REQUEST_URI'] ?? '/');
if ($requestTarget === '' || strlen($requestTarget) > 8192 || preg_match('/[\x00-\x1F\x7F]/', $requestTarget) === 1) {
    sendGatewayError(400);
}

$parts = parse_url($requestTarget);
if (!is_array($parts) || !isset($parts['path']) || !is_string($parts['path']) || !isPublicSeoPath($parts['path'])) {
    sendGatewayError(404);
}

if (!function_exists('curl_init')) {
    sendGatewayError(503);
}

$upstreamUrl = KUBUS_SEO_UPSTREAM_ORIGIN . $parts['path'];
if (isset($parts['query']) && is_string($parts['query']) && $parts['query'] !== '') {
    $upstreamUrl .= '?' . $parts['query'];
}

$requestHeaders = [
    'User-Agent: art.kubus-public-gateway/1.0',
    'X-Forwarded-Host: app.kubus.site',
    'X-Forwarded-Proto: https',
];
appendForwardHeader($requestHeaders, 'HTTP_ACCEPT', 'Accept');
appendForwardHeader($requestHeaders, 'HTTP_ACCEPT_LANGUAGE', 'Accept-Language');
appendForwardHeader($requestHeaders, 'HTTP_IF_NONE_MATCH', 'If-None-Match');
appendForwardHeader($requestHeaders, 'HTTP_IF_MODIFIED_SINCE', 'If-Modified-Since');

$remoteAddress = $_SERVER['REMOTE_ADDR'] ?? null;
if (is_string($remoteAddress) && filter_var($remoteAddress, FILTER_VALIDATE_IP) !== false) {
    $requestHeaders[] = 'X-Forwarded-For: ' . $remoteAddress;
}

$upstreamHeaders = [];
$curl = curl_init();
$options = [
    CURLOPT_URL => $upstreamUrl,
    CURLOPT_CUSTOMREQUEST => $method,
    CURLOPT_NOBODY => $method === 'HEAD',
    CURLOPT_RETURNTRANSFER => true,
    CURLOPT_FOLLOWLOCATION => false,
    CURLOPT_CONNECTTIMEOUT => 5,
    CURLOPT_TIMEOUT => 20,
    CURLOPT_HTTPHEADER => $requestHeaders,
    CURLOPT_HEADERFUNCTION => static function ($handle, string $line) use (&$upstreamHeaders): int {
        $length = strlen($line);
        $trimmed = trim($line);
        if ($trimmed === '') {
            return $length;
        }
        if (strpos($trimmed, 'HTTP/') === 0) {
            $upstreamHeaders = [];
            return $length;
        }
        $separator = strpos($trimmed, ':');
        if ($separator === false) {
            return $length;
        }
        $name = strtolower(trim(substr($trimmed, 0, $separator)));
        $value = trim(substr($trimmed, $separator + 1));
        if ($name !== '' && $value !== '' && preg_match('/[\r\n]/', $value) !== 1) {
            $upstreamHeaders[$name] = $value;
        }
        return $length;
    },
];

if (defined('CURLOPT_PROTOCOLS') && defined('CURLPROTO_HTTPS')) {
    $options[CURLOPT_PROTOCOLS] = CURLPROTO_HTTPS;
}
if (defined('CURL_HTTP_VERSION_2TLS')) {
    $options[CURLOPT_HTTP_VERSION] = CURL_HTTP_VERSION_2TLS;
}

curl_setopt_array($curl, $options);
$body = curl_exec($curl);
$status = (int) curl_getinfo($curl, CURLINFO_RESPONSE_CODE);
$failed = $body === false || $status < 100 || $status > 599;
curl_close($curl);

if ($failed) {
    sendGatewayError(503);
}

// A non-HTML 404 for the short institution address becomes the same not-found document served for unknown paths.
if ($status === 404 && strpos($parts['path'], '/i/') === 0
    && stripos($upstreamHeaders['content-type'] ?? '', 'text/html') !== 0) {
    $body = @file_get_contents(__DIR__ . '/404.html');
    if (!is_string($body)) {
        sendGatewayError(404);
    }
    $upstreamHeaders = [
        'content-type' => 'text/html; charset=utf-8',
        'content-security-policy' => KUBUS_TAKEOVER_CSP,
    ];
}

// The origin opt-out leaves its existing page unchanged.
$takeoverOff = strtolower($upstreamHeaders['x-kubus-takeover'] ?? '') === 'off';
$takeoverTarget = !$takeoverOff && $method === 'GET' && $status === 200 && is_string($body)
    ? takeoverTargetForPath($parts['path'])
    : null;
if ($takeoverTarget !== null) {
    $enhancedBody = injectTakeoverShell($body, $takeoverTarget);
    if ($enhancedBody !== null) {
        $body = $enhancedBody;
        $upstreamHeaders['content-security-policy'] = KUBUS_TAKEOVER_CSP;
        unset($upstreamHeaders['etag'], $upstreamHeaders['last-modified']);
    }
}

http_response_code($status);
$allowedResponseHeaders = [
    'cache-control' => 'Cache-Control',
    'content-language' => 'Content-Language',
    'content-security-policy' => 'Content-Security-Policy',
    'content-type' => 'Content-Type',
    'etag' => 'ETag',
    'last-modified' => 'Last-Modified',
    'link' => 'Link',
    'location' => 'Location',
    'retry-after' => 'Retry-After',
    'vary' => 'Vary',
    'x-robots-tag' => 'X-Robots-Tag',
    'x-kubus-backend-revision' => 'X-Kubus-Backend-Revision',
];

foreach ($allowedResponseHeaders as $sourceName => $responseName) {
    if (isset($upstreamHeaders[$sourceName])) {
        header($responseName . ': ' . $upstreamHeaders[$sourceName]);
    }
}
if ($status >= 400) {
    // A gone page keeps the origin's lifetime (contract 5.5); every other error is not stored.
    if ($status !== 410 || !isset($upstreamHeaders['cache-control'])) {
        header('Cache-Control: no-store, max-age=0');
    }
    header('X-Robots-Tag: noindex, follow');
}
if (!isset($upstreamHeaders['content-type'])) {
    header('Content-Type: text/html; charset=utf-8');
}
header('X-Content-Type-Options: nosniff');

$revision = webRevision();
if ($revision !== null) {
    header('X-Kubus-Web-Revision: ' . $revision);
}

if ($method !== 'HEAD' && $status !== 204 && $status !== 304) {
    echo $body;
}
