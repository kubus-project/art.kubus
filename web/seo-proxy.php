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
    . '#flutter-takeover-status{box-sizing:border-box;display:flex;flex-wrap:wrap;align-items:center;column-gap:.875rem;row-gap:.5rem;position:fixed;left:0;right:0;bottom:0;z-index:20;width:auto;padding:.75rem 1rem .875rem;border-top:1px solid var(--s-rule);background:var(--s-bg);color:var(--s-text);line-height:1.5}'
    . '#flutter-takeover-status[hidden]{display:none}'
    . 'html.kubus-takeover-capable #flutter-takeover-status[hidden][data-state=pending]{display:flex}'
    . '#flutter-takeover-status[data-state=slow]{color:var(--s-muted)}'
    . '#flutter-takeover-status .takeover-globe{--g:3.25rem;flex:none;display:grid;width:var(--g);height:var(--g);color:var(--s-accent)}'
    . '#flutter-takeover-status .takeover-head{flex:1 1 12rem;min-width:0;display:grid;gap:.125rem}'
    . '#flutter-takeover-status [data-kubus-takeover-message]{display:block;margin:0;overflow-wrap:anywhere;font-size:clamp(1.5rem,1.1rem + 1.6vw,2.25rem);font-weight:600;line-height:1.12;letter-spacing:-.01em;text-wrap:balance;color:var(--s-text)}'
    . '#flutter-takeover-status .takeover-note{flex:1 1 100%;max-width:36rem;font-size:.875rem;line-height:1.4;color:var(--s-muted)}'
    . '#flutter-takeover-status .takeover-trace{position:absolute;left:0;right:0;bottom:0;overflow:hidden;width:auto;height:2px;background:var(--s-rule)}'
    . '#flutter-takeover-status .takeover-actions{flex:1 1 100%;display:grid;grid-template-columns:repeat(auto-fit,minmax(7.5rem,1fr));gap:.75rem;margin-top:.125rem}'
    . '#flutter-takeover-status [data-kubus-takeover-refresh],#flutter-takeover-status [data-kubus-takeover-app]{display:inline-flex;align-items:center;justify-content:center;min-height:2.75rem;padding:.5rem 1.25rem;border:1px solid var(--s-text);border-radius:.25rem;background:transparent;color:var(--s-text);font:inherit;font-weight:600;line-height:1.25;text-align:center;text-decoration:none;cursor:pointer}'
    . '#flutter-takeover-status [data-kubus-takeover-app],#flutter-takeover-status[data-state=failed] [data-kubus-takeover-refresh]{background:var(--s-accent);border-color:var(--s-accent);color:var(--s-on)}'
    . '#flutter-takeover-status[data-state=failed] [data-kubus-takeover-app]{background:transparent;border-color:var(--s-text);color:var(--s-text)}'
    . '#flutter-takeover-status [data-kubus-takeover-refresh]:disabled{border-style:dashed;background:transparent;color:var(--s-muted);cursor:default}'
    . '#flutter-takeover-status [data-kubus-takeover-refresh]:focus-visible,#flutter-takeover-status [data-kubus-takeover-app]:focus-visible{outline:3px solid var(--s-focus);outline-offset:3px}'
    . '@media(min-width:760px){#flutter-takeover-status{position:fixed;left:auto;right:1.5rem;bottom:1.5rem;width:min(30rem,calc(100% - 3rem));display:grid;grid-template-columns:auto minmax(0,1fr);column-gap:1.25rem;padding:1.25rem;border:1px solid var(--s-rule);border-radius:.5rem}#flutter-takeover-status .takeover-globe{--g:5.5rem;grid-area:1/1/5/2}#flutter-takeover-status .takeover-head{grid-area:1/2;gap:.625rem}#flutter-takeover-status .takeover-note{grid-area:2/2;font-size:1rem;line-height:1.55}#flutter-takeover-status .takeover-trace{position:relative;left:auto;right:auto;bottom:auto;width:min(100%,22rem);grid-area:3/2}#flutter-takeover-status .takeover-actions{grid-area:4/2;display:flex;flex-wrap:wrap;margin-top:.75rem}html.kubus-takeover-capable #flutter-takeover-status[hidden][data-state=pending]{display:grid}}'
    . '#flutter-takeover-status .takeover-globe>*{grid-area:1/1;width:100%;height:100%}'
    . '#flutter-takeover-status .tg-d{fill:var(--s-bg)}'
    . '#flutter-takeover-status .tg-pose{opacity:0}'
    . '#flutter-takeover-status .tg-p0{opacity:1}'
    . '#flutter-takeover-status .tg-orbit{display:grid;place-items:center;transform:rotate(-24deg)}'
    . '#flutter-takeover-status .ts{width:calc(var(--g)*.0375);height:calc(var(--g)*.0375);border-radius:50%;background:currentColor;opacity:.65;transform:translate(calc(var(--g)*.475),0)}'
    . '#flutter-takeover-status:is([data-state=loading],[data-state=slow]) .tg-pose{animation:kubus-pose 8s linear infinite}#flutter-takeover-status:is([data-state=loading],[data-state=slow]) .tg-p1{animation-delay:-6s}#flutter-takeover-status:is([data-state=loading],[data-state=slow]) .tg-p2{animation-delay:-4s}#flutter-takeover-status:is([data-state=loading],[data-state=slow]) .tg-p3{animation-delay:-2s}#flutter-takeover-status:is([data-state=loading],[data-state=slow]) .ts{animation:kubus-orbit 8s linear infinite}#flutter-takeover-status:is([data-state=loading],[data-state=slow]) .takeover-trace::after{animation:kubus-trace 2.6s cubic-bezier(.45,0,.55,1) infinite}'
    . '#flutter-takeover-status .takeover-trace::after{content:"";position:absolute;inset:0 auto 0 0;width:34%;background:var(--s-accent);transform:translateX(-100%)}'
    . '@keyframes kubus-pose{0%{opacity:1}25%{opacity:0}75%{opacity:0}100%{opacity:1}}'
    . '@keyframes kubus-orbit{0%{transform:translate(calc(var(--g)*0.475),calc(var(--g)*0));opacity:0.65}6.25%{transform:translate(calc(var(--g)*0.4388),calc(var(--g)*0.0619));opacity:1}12.5%{transform:translate(calc(var(--g)*0.3359),calc(var(--g)*0.1143));opacity:1}18.75%{transform:translate(calc(var(--g)*0.1818),calc(var(--g)*0.1494));opacity:1}25%{transform:translate(calc(var(--g)*0),calc(var(--g)*0.1617));opacity:1}31.25%{transform:translate(calc(var(--g)*-0.1818),calc(var(--g)*0.1494));opacity:1}37.5%{transform:translate(calc(var(--g)*-0.3359),calc(var(--g)*0.1143));opacity:1}43.75%{transform:translate(calc(var(--g)*-0.4388),calc(var(--g)*0.0619));opacity:1}50%{transform:translate(calc(var(--g)*-0.475),calc(var(--g)*0));opacity:0.65}56.25%{transform:translate(calc(var(--g)*-0.4388),calc(var(--g)*-0.0619));opacity:0.3}62.5%{transform:translate(calc(var(--g)*-0.3359),calc(var(--g)*-0.1143));opacity:0.3}68.75%{transform:translate(calc(var(--g)*-0.1818),calc(var(--g)*-0.1494));opacity:0.3}75%{transform:translate(calc(var(--g)*0),calc(var(--g)*-0.1617));opacity:0.3}81.25%{transform:translate(calc(var(--g)*0.1818),calc(var(--g)*-0.1494));opacity:0.3}87.5%{transform:translate(calc(var(--g)*0.3359),calc(var(--g)*-0.1143));opacity:0.3}93.75%{transform:translate(calc(var(--g)*0.4388),calc(var(--g)*-0.0619));opacity:0.3}100%{transform:translate(calc(var(--g)*0.475),calc(var(--g)*0));opacity:0.65}}'
    . '@keyframes kubus-trace{from{transform:translateX(-100%)}to{transform:translateX(300%)}}'
    . '#flutter-takeover-status[data-state=failed] .takeover-note,#flutter-takeover-status[data-state=failed] .takeover-trace,#flutter-takeover-status[data-state=failed] .tg-orbit{display:none}'
    . '#flutter-takeover-status[data-paused] .tg-pose,#flutter-takeover-status[data-paused] .ts,#flutter-takeover-status[data-paused] .takeover-trace::after{animation-play-state:paused!important}'
    . '@media(prefers-reduced-motion:reduce){#flutter-takeover-status .tg-pose,#flutter-takeover-status .ts,#flutter-takeover-status .takeover-trace::after{animation:none!important}#flutter-takeover-status .takeover-trace::after{display:none}}'
    . '#flutter-takeover-status[data-state=failed] .tg-pose:not(.tg-p0){opacity:0}'
    . '#flutter-takeover-status[data-state=failed]{row-gap:0}#flutter-takeover-status[data-state=failed] .takeover-actions{margin-top:.75rem}';

const KUBUS_TAKEOVER_GLOBE_SVG = '<span class="takeover-globe" aria-hidden="true"><svg viewBox="0 0 120 120" aria-hidden="true" focusable="false"><g transform="rotate(-24 60 60)"><g transform="translate(0 60) scale(1 .34) translate(0 -60)"><circle cx="60" cy="60" r="57" fill="none" stroke="currentColor" stroke-width="1" stroke-dasharray="2 4" vector-effect="non-scaling-stroke"/></g></g><circle class="tg-d" cx="60" cy="60" r="44"/><g fill="none" stroke="currentColor"><circle cx="60" cy="60" r="44" stroke-width="2"/><path d="M16 60h88M22 38h76M22 82h76M38 22h44M38 98h44" stroke-width="1.25" stroke-opacity=".4"/></g></svg><svg viewBox="0 0 120 120" aria-hidden="true" focusable="false" class="tg-pose tg-p0"><g fill="none" stroke="currentColor" stroke-width="1.25"><ellipse cx="60" cy="60" rx="5.7" ry="44"/><ellipse cx="60" cy="60" rx="40.7" ry="44"/><ellipse cx="60" cy="60" rx="34.9" ry="44"/></g></svg><svg viewBox="0 0 120 120" aria-hidden="true" focusable="false" class="tg-pose tg-p1"><g fill="none" stroke="currentColor" stroke-width="1.25"><ellipse cx="60" cy="60" rx="16.8" ry="44"/><ellipse cx="60" cy="60" rx="43.6" ry="44"/><ellipse cx="60" cy="60" rx="26.8" ry="44"/></g></svg><svg viewBox="0 0 120 120" aria-hidden="true" focusable="false" class="tg-pose tg-p2"><g fill="none" stroke="currentColor" stroke-width="1.25"><ellipse cx="60" cy="60" rx="26.8" ry="44"/><ellipse cx="60" cy="60" rx="43.6" ry="44"/><ellipse cx="60" cy="60" rx="16.8" ry="44"/></g></svg><svg viewBox="0 0 120 120" aria-hidden="true" focusable="false" class="tg-pose tg-p3"><g fill="none" stroke="currentColor" stroke-width="1.25"><ellipse cx="60" cy="60" rx="34.9" ry="44"/><ellipse cx="60" cy="60" rx="40.7" ry="44"/><ellipse cx="60" cy="60" rx="5.7" ry="44"/></g></svg><svg viewBox="0 0 120 120" aria-hidden="true" focusable="false"><g transform="rotate(-24 60 60)"><g transform="translate(0 60) scale(1 .34) translate(0 -60)"><path d="M3 60a57 57 0 0 0 114 0" fill="none" stroke="currentColor" stroke-width="1.5" vector-effect="non-scaling-stroke"/></g></g></svg><span class="tg-orbit"><span class="ts"></span></span></span>';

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
        '#^/(?:a|u|e|x|p|c|n|m|artwork|artworks|profile|profiles|user|users|post|posts|event|events|exhibition|exhibitions|collection|collections|nft|nfts|collectible|collectibles|marker|markers|art-marker|art-markers)/[^/]+/?$#',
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
 * The section starts hidden; the takeover script reveals it at once.
 */
// Pending: the message and the globe only. The actions (Retry, Open in art.kubus) stay hidden until the section
// fails, so the pending panel has no link (contract 7.2). The inline display rule keeps them hidden before the script runs.
function takeoverStatusMarkup(string $locale, string $appPath): string
{
    $copy = KUBUS_TAKEOVER_COPY[$locale];
    $href = takeoverEscape($appPath);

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

    // The host carries the backend's bytes too (escapeHtml): takeoverEscape writes the apostrophe as &#39;.
    $type = takeoverEscape((string) $target['type']);
    $id = takeoverEscape((string) $target['id']);
    $path = takeoverEscape((string) $target['path']);
    $takeoverStyle = '<base href="/"><style id="kubus-takeover-edge-style">#flutter-takeover-status{font-size:16px}#public-document{display:flex;flex-direction:column;flex:1 0 auto}#flutter-host{position:fixed;inset:0;width:100%;height:100%;z-index:1000;visibility:visible;opacity:1;pointer-events:none;background:inherit}#public-document{position:relative;z-index:1001;min-height:100vh;background:inherit;opacity:1;transition:opacity 200ms ease}html.kubus-takeover-active #flutter-host{pointer-events:auto}html.kubus-takeover-active #public-document{opacity:0;pointer-events:none}html.kubus-takeover-complete #public-document{visibility:hidden}@media(prefers-reduced-motion:reduce){#public-document{transition-duration:.01ms!important}}' . KUBUS_TAKEOVER_STATUS_CSS . '</style>';
    // The capability handshake runs before first paint, so the section can be painted with no layout shift.
    // It is emitted once; a page that already carries it keeps its own tag.
    $capabilityScript = stripos($html, 'takeover_capability.js') === false
        ? '<script src="/takeover_capability.js"></script>'
        : '';
    $html = preg_replace('/<\/head>/i', $takeoverStyle . $capabilityScript . '</head>', $html, 1);
    if (!is_string($html)) {
        return null;
    }

    // Decided before the wrapper and host exist: a page that already carries a status section gets no second one.
    $needsStatus = stripos($html, 'data-kubus-takeover-status') === false;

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

$takeoverTarget = $method === 'GET' && $status === 200 && is_string($body)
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
