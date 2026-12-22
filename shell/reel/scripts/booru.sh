#!/usr/bin/env bash
# Network helper for the Booru panel (BooruPanel.qml).
# All requests go through curl with one User-Agent so the sites can identify us.
#
#   booru.sh search <site> <page> <limit> <tags>
#       stdout: "OK" then one JSON array line, or "ERR <kind> <message>"
#       kinds: offline timeout blocked ratelimit http parse
#   booru.sh tags <site> <word>
#       stdout: "OK" then a JSON array of [name, post_count] (most used first),
#       or "ERR <kind> <message>". Used for tag suggestions.
#   booru.sh thumbs <cache_dir> <md5> <url> [<md5> <url> ...]
#       stdout: "T <md5>" for each thumbnail that is ready (cached or downloaded)
#   booru.sh fetch <url> <dest_file>
#       stdout: "OK <dest_file>" or "ERR <kind> <message>"
#
# Every site's answer is converted to one shape for the panel:
#   { id, md5, rating (s|q|e), score, tags, width, height, file_ext, file_size,
#     preview_url, sample_url, file_url }
# The panel asks for safe posts by adding the tag "rating:safe"; each site's
# own spelling of that is filled in here.
#
# API keys (optional) are read from ~/.config/serpantinum/booru-keys.conf.

set -u

UA="Reel-Booru/1.0 (Quickshell desktop panel)"
CACHE="${QS_CACHE_DIR:-$HOME/.cache/serpantinum}/booru"
KEYS_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/serpantinum/booru-keys.conf"
MIN_GAP_MS=1100   # at least this long between API calls to the same site
mkdir -p "$CACHE"

# Read one KEY=value line from the keys file (the file is never executed).
key() {
    [[ -r "$KEYS_FILE" ]] || return 0
    sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$KEYS_FILE" | tail -n 1 | tr -d '"'"'"' \r'
}

# Sets KIND (API family) and BASE for a site name.
site_info() {
    case "$1" in
        yandere)   KIND=moebooru;  BASE="https://yande.re" ;;
        # konachan.com sits behind a Cloudflare browser challenge (HTTP 403 for
        # non-browser clients). konachan.net is the official safe-only mirror
        # with the same API, so we use that.
        konachan)  KIND=moebooru;  BASE="https://konachan.net" ;;
        sakuga)    KIND=moebooru;  BASE="https://www.sakugabooru.com" ;;
        aibooru)   KIND=danbooru;  BASE="https://aibooru.online" ;;
        gelbooru)  KIND=gelbooru;  BASE="https://gelbooru.com" ;;
        wallhaven) KIND=wallhaven; BASE="https://wallhaven.cc" ;;
        *) return 1 ;;
    esac
}

# Map a curl exit code to an error kind for the UI.
curl_error() {
    case "$1" in
        6)        echo "offline Could not resolve host (no network or DNS blocked)" ;;
        7)        echo "offline Could not connect (no network, or the site is blocked)" ;;
        28)       echo "timeout The request timed out" ;;
        35|60|51) echo "blocked TLS handshake failed (the site may be blocked on this network)" ;;
        56|52)    echo "blocked Connection was reset (the site may be blocked on this network)" ;;
        *)        echo "http curl failed with exit code $1" ;;
    esac
}

# Wait so that API calls to one site are at least MIN_GAP_MS apart,
# even if several panels or retries fire at once.
throttle() {
    local stamp="$CACHE/.last_$1"
    exec 9>"$CACHE/.lock_$1"
    flock 9
    local now last wait
    now=$(date +%s%3N)
    last=$(cat "$stamp" 2>/dev/null || echo 0)
    wait=$(( last + MIN_GAP_MS - now ))
    if (( wait > 0 )); then sleep "$(printf '0.%03d' "$wait")"; fi
    date +%s%3N > "$stamp"
    exec 9>&-
}

# api_get <url> [curl -G data args...]
# Downloads into $BODY. On failure prints "ERR ..." and returns 1.
api_get() {
    local url="$1" code rc msg; shift
    BODY=$(mktemp "$CACHE/.resp.XXXXXX")
    code=$(curl -sS -G -m 20 --compressed -A "$UA" -H "Accept: application/json" \
        "$@" -o "$BODY" -w '%{http_code}' "$url" 2>/dev/null)
    rc=$?
    if (( rc != 0 )); then echo "ERR $(curl_error "$rc")"; rm -f "$BODY"; return 1; fi
    [[ "$code" == 200 ]] && return 0
    # Danbooru-style APIs explain errors in a JSON "message" field.
    msg=$(jq -r '.message // .error // empty' "$BODY" 2>/dev/null | head -c 200)
    case "$code" in
        429|421|509) echo "ERR ratelimit The site is rate limiting requests (HTTP $code)" ;;
        401) echo "ERR blocked The site rejected the request. Check the API key in $KEYS_FILE (HTTP 401)" ;;
        403|503)
            if grep -qiE 'just a moment|cloudflare|cf-chl|challenge' "$BODY"; then
                echo "ERR blocked The site answered with a Cloudflare browser challenge (HTTP $code)"
            elif [[ "$code" == 503 ]]; then
                echo "ERR ratelimit The site is overloaded or rate limiting (HTTP 503)"
            else
                echo "ERR blocked Access denied${msg:+: $msg} (HTTP 403)"
            fi ;;
        *) echo "ERR http ${msg:-The site returned an error} (HTTP $code)" ;;
    esac
    rm -f "$BODY"; return 1
}

# Replace the panel's generic "rating:safe" with the site's own tag.
site_tags() {
    local tags="$1"   # moebooru and wallhaven (handled in cmd_search) keep it as-is
    case "$KIND" in
        danbooru) tags="${tags//rating:safe/rating:g}" ;;
        gelbooru) tags="${tags//rating:safe/rating:general}" ;;
    esac
    echo "$tags"
}

JQ_MOEBOORU='[ .[] | select(.preview_url != null and .preview_url != "") | {
    id, md5, rating, score, tags, width, height, file_ext, file_size, preview_url,
    sample_url: (.sample_url // .jpeg_url // .file_url), file_url: (.file_url // .jpeg_url)
} ]'

# Danbooru ratings: g(eneral) s(ensitive) q(uestionable) e(xplicit).
# Mapped onto the moebooru letters the panel uses: general -> safe.
JQ_DANBOORU='def variant($v; t): ($v | map(select(.type == t)) | .[0].url) // null;
if type != "array" then error("not a list") else . end
| [ .[] | select(.md5 != null and .preview_file_url != null)
        | select(.file_ext != "zip" and .file_ext != "swf")
        | (.media_asset.variants // []) as $v | {
    id, md5, rating: ({g:"s", s:"q", q:"q", e:"e"}[.rating] // "q"), score,
    tags: .tag_string, width: .image_width, height: .image_height, file_ext, file_size,
    preview_url: (variant($v; "360x360") // .preview_file_url),
    sample_url: (if (.file_ext == "mp4" or .file_ext == "webm") then .file_url
                 else (variant($v; "sample") // .file_url) end),
    file_url
} ]'

JQ_GELBOORU='[ (.post // [])[] | select(.preview_url != null and .preview_url != "") | {
    id, md5, rating: ({general:"s", sensitive:"q", questionable:"q", explicit:"e"}[.rating] // "q"),
    score, tags, width, height, file_ext: (.image | split(".") | last), file_size: 0, preview_url,
    sample_url: (if .sample == 1 and (.sample_url // "") != "" then .sample_url else .file_url end),
    file_url
} ]'

# Wallhaven has no md5 field, so a stable id-based key is used for caching.
JQ_WALLHAVEN='[ (.data // [])[] | {
    id, md5: ("wallhaven-" + .id), rating: ({sfw:"s", sketchy:"q", nsfw:"e"}[.purity] // "q"),
    score: .favorites, tags: "", width: .dimension_x, height: .dimension_y,
    file_ext: (.path | split(".") | last), file_size, preview_url: .thumbs.small,
    sample_url: .path, file_url: .path
} ]'

cmd_search() {
    local site="$1" page="$2" limit="$3" tags="$4" filter out
    site_info "$site" || { echo "ERR http Unknown site: $site"; return; }
    throttle "$site"
    tags=$(site_tags "$tags")
    case "$KIND" in
        moebooru)
            api_get "$BASE/post.json" --data-urlencode "tags=$tags" \
                --data-urlencode "limit=$limit" --data-urlencode "page=$page" || return
            filter="$JQ_MOEBOORU" ;;
        danbooru)
            api_get "$BASE/posts.json" --data-urlencode "tags=$tags" \
                --data-urlencode "limit=$limit" --data-urlencode "page=$page" || return
            filter="$JQ_DANBOORU" ;;
        gelbooru)
            local gkey guser
            gkey=$(key GELBOORU_API_KEY); guser=$(key GELBOORU_USER_ID)
            if [[ -z "$gkey" || -z "$guser" ]]; then
                echo "ERR blocked Gelbooru needs an API key. Add GELBOORU_API_KEY and GELBOORU_USER_ID to $KEYS_FILE"
                return
            fi
            api_get "$BASE/index.php" --data "page=dapi" --data "s=post" --data "q=index" --data "json=1" \
                --data-urlencode "tags=$tags" --data-urlencode "limit=$limit" \
                --data-urlencode "pid=$(( page - 1 ))" \
                --data-urlencode "api_key=$gkey" --data-urlencode "user_id=$guser" || return
            filter="$JQ_GELBOORU" ;;
        wallhaven)
            # Wallhaven searches keywords, not exact tags. "rating:safe" becomes the
            # sfw purity filter; without it, sketchy is included too (nsfw needs a key).
            local purity=110 q word words=()
            for word in $tags; do
                if [[ "$word" == rating:safe ]]; then purity=100
                elif [[ "$word" != rating:* && "$word" != -rating:* ]]; then words+=("${word//_/ }")
                fi
            done
            q="${words[*]:-}"
            local args=(--data "categories=010" --data "purity=$purity" --data-urlencode "page=$page")
            if [[ -n "$q" ]]; then args+=(--data-urlencode "q=$q" --data "sorting=relevance")
            else args+=(--data "sorting=toplist" --data "topRange=1M"); fi
            local wkey; wkey=$(key WALLHAVEN_API_KEY)
            [[ -n "$wkey" ]] && args+=(--data-urlencode "apikey=$wkey")
            api_get "$BASE/api/v1/search" "${args[@]}" || return
            filter="$JQ_WALLHAVEN" ;;
    esac
    if ! out=$(jq -c "$filter" "$BODY" 2>/dev/null); then
        echo "ERR parse The site did not return valid JSON (it may be blocked or down)"
        rm -f "$BODY"; return
    fi
    rm -f "$BODY"
    echo "OK"
    echo "$out"
}

# Tag suggestions: real tag names containing <word>, most used first.
cmd_tags() {
    local site="$1" word="$2" filter
    site_info "$site" || { echo "ERR http Unknown site: $site"; return; }
    case "$KIND" in
        wallhaven) echo "OK"; echo "[]"; return ;;   # no tag search API
    esac
    throttle "$site"
    case "$KIND" in
        moebooru)
            api_get "$BASE/tag.json" --data-urlencode "name=*${word}*" --data "order=count" --data "limit=12" || return
            filter='[ .[] | select(.count > 0) | [.name, .count] ] | .[0:8]' ;;
        danbooru)
            api_get "$BASE/tags.json" --data-urlencode "search[name_matches]=*${word}*" \
                --data "search[order]=count" --data "limit=12" || return
            filter='[ .[] | select(.post_count > 0) | [.name, .post_count] ] | .[0:8]' ;;
        gelbooru)
            api_get "$BASE/index.php" --data "page=dapi" --data "s=tag" --data "q=index" --data "json=1" \
                --data-urlencode "name_pattern=%${word}%" --data "orderby=count" --data "order=desc" --data "limit=12" \
                --data-urlencode "api_key=$(key GELBOORU_API_KEY)" --data-urlencode "user_id=$(key GELBOORU_USER_ID)" || return
            filter='[ (.tag // [])[] | select(.count > 0) | [.name, .count] ] | .[0:8]' ;;
    esac
    local out
    if ! out=$(jq -c "$filter" "$BODY" 2>/dev/null); then
        rm -f "$BODY"; echo "ERR parse Tag lookup did not return JSON"; return
    fi
    rm -f "$BODY"
    echo "OK"
    echo "$out"
}

# Download one thumbnail into the cache (called in parallel by cmd_thumbs).
fetch_thumb() {
    local dir="$1" md5="$2" url="$3" dest tmp
    dest="$dir/$md5.jpg"
    if [[ ! -s "$dest" ]]; then
        tmp="$dest.part.$$"
        # -L: some image hosts redirect. Never cache an HTML error page as a thumbnail.
        if curl -sS -f -L -m 25 --retry 1 -A "$UA" -o "$tmp" "$url" 2>/dev/null && [[ -s "$tmp" ]] \
            && ! head -c 64 "$tmp" | grep -qiE '<(!doctype|html)'; then
            mv -f "$tmp" "$dest"
        else
            rm -f "$tmp"; return
        fi
    fi
    echo "T $md5"
}
export -f fetch_thumb
export UA

cmd_thumbs() {
    local dir="$1"; shift
    mkdir -p "$dir"
    # 4 parallel downloads: fast enough, polite to the image hosts.
    while (( $# >= 2 )); do
        printf '%s\0%s\0' "$1" "$2"; shift 2
    done | xargs -0 -n 2 -P 4 bash -c 'fetch_thumb "$0" "$1" "$2"' "$dir"
}

cmd_fetch() {
    local url="$1" dest="$2" tmp code rc
    if [[ -s "$dest" ]]; then echo "OK $dest"; return; fi
    mkdir -p "$(dirname "$dest")"
    tmp="$dest.part.$$"
    code=$(curl -sS -L -m 300 -A "$UA" -o "$tmp" -w '%{http_code}' "$url" 2>/dev/null)
    rc=$?
    if (( rc != 0 )); then
        rm -f "$tmp"; echo "ERR $(curl_error "$rc")"; return
    fi
    if [[ "$code" != 200 || ! -s "$tmp" ]]; then
        rm -f "$tmp"
        if [[ "$code" == 429 ]]; then echo "ERR ratelimit Rate limited (HTTP 429)"
        else echo "ERR http Download failed (HTTP $code)"; fi
        return
    fi
    mv -f "$tmp" "$dest"
    echo "OK $dest"
}

case "${1:-}" in
    search) shift; cmd_search "${1:-yandere}" "${2:-1}" "${3:-30}" "${4:-}" ;;
    tags)   shift; cmd_tags "${1:-yandere}" "${2:-}" ;;
    thumbs) shift; cmd_thumbs "$@" ;;
    fetch)  shift; cmd_fetch "$1" "$2" ;;
    *) echo "usage: booru.sh search|tags|thumbs|fetch ..." >&2; exit 2 ;;
esac
