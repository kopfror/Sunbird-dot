#!/usr/bin/env bash

source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/caching.sh"
source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/config.sh"

export LC_ALL=C

VERBOSE=false
FORCE_REFRESH=false

for arg in "$@"; do
    if [[ "$arg" == "--verbose" || "$arg" == "-v" ]]; then
        VERBOSE=true
    elif [[ "$arg" == "--refresh" || "$arg" == "-r" ]]; then
        FORCE_REFRESH=true
    fi
done

log_debug() {
    if [[ "$VERBOSE" == "true" ]]; then
        echo -e "\e[1;34m[LOCATION-DEBUG]\e[0m $1" >&2
    fi
}

LOC_CACHE_FILE="${QS_CACHE_DIR}/location.json"

get_existing_location() {
    local gen loc
    gen="$(get_setting "general" '{}')"
    loc="$(echo "$gen" | jq -c 'if type == "object" then (.location // empty) else empty end' 2>/dev/null)"
    if [[ -n "$loc" && "$loc" != "null" ]] && echo "$loc" | jq -e '(.latitude != null and .longitude != null) and ((.latitude != 0 or .longitude != 0) or .source == "manual")' >/dev/null 2>&1; then
        echo "$loc"
        return
    fi
    if [[ -f "$LOC_CACHE_FILE" ]]; then
        loc="$(jq -c 'if type == "object" and .latitude != null and .longitude != null and ((.latitude != 0 or .longitude != 0) or .source == "manual") then . else empty end' "$LOC_CACHE_FILE" 2>/dev/null)"
        if [[ -n "$loc" && "$loc" != "null" ]]; then
            echo "$loc"
            return
        fi
    fi
}

save_location() {
    local loc_data="$1"
    mkdir -p "$(dirname "$LOC_CACHE_FILE")"
    local tmp="${LOC_CACHE_FILE}.tmp.$$"
    printf '%s\n' "$loc_data" > "$tmp" && mv -f "$tmp" "$LOC_CACHE_FILE"

    if [[ -S "${RYOKU_SHELL_SOCK:-}" ]]; then
        local gen updated
        gen="$(get_setting "general" '{}')"
        echo "$gen" | jq -e 'type == "object"' >/dev/null 2>&1 || gen='{}'
        updated="$(echo "$gen" | jq --argjson loc "$loc_data" '.location = $loc')"
        set_setting "general" "$updated"
    fi

    # Only kick a weather refresh on explicit manual --refresh; never when
    # invoked from weather.sh (which caused a recursive background loop).
    if [[ "$FORCE_REFRESH" == "true" && -z "${WEATHER_SH_CALLER:-}" ]]; then
        "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/weather.sh" --getdata >/dev/null 2>&1 &
    fi
}

try_ip_api_com() {
    log_debug "Attempting primary provider: ip-api.com..."
    local resp
    resp="$(curl -s --max-time 6 "http://ip-api.com/json/?fields=status,message,query,lat,lon,city,regionName,region,country,countryCode,zip,timezone,currency,as,org" 2>/dev/null)"
    if echo "$resp" | jq -e '.status == "success" and .lat != null and .lon != null' >/dev/null 2>&1; then
        echo "$resp" | jq -c '{
            ip: (.query // null),
            latitude: .lat,
            longitude: .lon,
            city: (.city // "Unknown"),
            region: (.regionName // "Unknown"),
            region_code: (.region // null),
            country_name: (.country // "Unknown"),
            country_code: (.countryCode // null),
            postal: (.zip // null),
            timezone: (.timezone // "UTC"),
            utc_offset: null,
            currency: (.currency // null),
            languages: null,
            asn: (.as // null),
            org: (.org // null),
            source: "ip-api.com"
        }'
        return 0
    fi
    return 1
}

try_ipwhois() {
    log_debug "ip-api.com failed. Falling back to ipwho.is..."
    local resp
    resp="$(curl -s --max-time 6 "https://ipwho.is/" 2>/dev/null)"
    if echo "$resp" | jq -e '.success == true and .latitude != null and .longitude != null' >/dev/null 2>&1; then
        echo "$resp" | jq -c '{
            ip: (.ip // null),
            latitude: .latitude,
            longitude: .longitude,
            city: (.city // "Unknown"),
            region: (.region // "Unknown"),
            region_code: (.region_code // null),
            country_name: (.country // "Unknown"),
            country_code: (.country_code // null),
            postal: (.postal // null),
            timezone: (.timezone.id // "UTC"),
            utc_offset: (.timezone.utc // null),
            currency: (.connection.currency // null),
            languages: null,
            asn: ((.connection.asn | tostring) // null),
            org: (.connection.org // null),
            source: "ipwho.is"
        }'
        return 0
    fi
    return 1
}

try_ipapi() {
    log_debug "ipwho.is failed. Falling back to ipapi.co..."
    local resp
    resp="$(curl -s --max-time 6 -H "User-Agent: serpantinum-location/1.0" "https://ipapi.co/json/" 2>/dev/null)"
    if echo "$resp" | jq -e '(.error | not) and .latitude != null and .longitude != null' >/dev/null 2>&1; then
        echo "$resp" | jq -c '{
            ip: (.ip // null),
            latitude: .latitude,
            longitude: .longitude,
            city: (.city // "Unknown"),
            region: (.region // "Unknown"),
            region_code: (.region_code // null),
            country_name: (.country_name // "Unknown"),
            country_code: (.country_code // null),
            postal: (.postal // null),
            timezone: (.timezone // "UTC"),
            utc_offset: (.utc_offset // null),
            currency: (.currency // null),
            languages: (.languages // null),
            asn: (.asn // null),
            org: (.org // null),
            source: "ipapi.co"
        }'
        return 0
    fi
    return 1
}

fetch_ip_location() {
    local res
    if res="$(try_ip_api_com)" && [[ -n "$res" ]]; then
        echo "$res"
        return 0
    fi
    if res="$(try_ipwhois)" && [[ -n "$res" ]]; then
        echo "$res"
        return 0
    fi
    if res="$(try_ipapi)" && [[ -n "$res" ]]; then
        echo "$res"
        return 0
    fi
    return 1
}

resolve_location() {
    local existing
    existing="$(get_existing_location)"

    local source
    source="$(echo "$existing" | jq -r '.source // empty' 2>/dev/null)"

    if [[ "$source" == "manual" && "$FORCE_REFRESH" == "false" ]]; then
        echo "$existing"
        return
    fi

    if [[ "$FORCE_REFRESH" == "false" && -n "$existing" && "$existing" != "null" ]]; then
        local updated_at current_time diff
        updated_at=$(echo "$existing" | jq -r '.updated_at // 0')
        current_time=$(date +%s)
        diff=$((current_time - updated_at))
        log_debug "Found cached location. Age: $diff seconds."
        if [ $diff -lt 86400 ]; then
            log_debug "Cached location is fresh. Returning existing data."
            echo "$existing"
            return
        fi
    fi

    log_debug "Fetching location details..."
    local raw_loc
    raw_loc="$(fetch_ip_location)"

    if [[ -n "$raw_loc" && "$raw_loc" != "null" ]]; then
        log_debug "Geolocation retrieved successfully."
        local now
        now=$(date +%s)
        local final_loc
        final_loc=$(echo "$raw_loc" | jq -c --argjson ts "$now" '. + {updated_at: $ts}')
        save_location "$final_loc"
        echo "$final_loc"
    elif [[ -n "$existing" && "$existing" != "null" ]]; then
        log_debug "All providers failed. Falling back to existing cached location."
        echo "$existing"
    else
        log_debug "No location data or config available. Returning fallback payload without caching."
        echo '{"latitude": 0.0, "longitude": 0.0, "city": "Unknown", "region": "Unknown", "country_name": "Unknown", "timezone": "UTC", "updated_at": 0}'
    fi
}


resolve_location
