#!/usr/bin/env bash

set -euo pipefail

amnezia_service=""
amnezia_item_path=""
amnezia_menu_path=""

find_amnezia() {
    local registry entry service path id menu

    registry="$(busctl --user get-property \
        org.kde.StatusNotifierWatcher \
        /StatusNotifierWatcher \
        org.kde.StatusNotifierWatcher \
        RegisteredStatusNotifierItems 2>/dev/null || true)"

    while IFS= read -r entry; do
        [[ -n "${entry}" ]] || continue
        service="${entry%%/*}"
        path="/${entry#*/}"
        id="$(busctl --user get-property "${service}" "${path}" \
            org.kde.StatusNotifierItem Id 2>/dev/null || true)"
        [[ "${id}" == *'"AmneziaVPN"'* ]] || continue

        menu="$(busctl --user get-property "${service}" "${path}" \
            org.kde.StatusNotifierItem Menu 2>/dev/null || true)"
        menu="${menu#*\"}"
        menu="${menu%%\"*}"
        [[ -n "${menu}" ]] || return 1

        amnezia_service="${service}"
        amnezia_item_path="${path}"
        amnezia_menu_path="${menu}"
        return 0
    done < <(printf '%s\n' "${registry}" | tr '"' '\n' | awk '/\/(StatusNotifierItem|NotificationItem\/[^/]*)$/')

    return 1
}

menu_layout() {
    busctl --json=short --user call -- \
        "${amnezia_service}" "${amnezia_menu_path}" \
        com.canonical.dbusmenu GetLayout iias 0 1 1 label 2>/dev/null
}

action_details() {
    local layout
    layout="$(menu_layout)" || return 1
    jq -r '
        .. | objects
        | select(.type? == "(ia{sv}av)")
        | .data
        | select((.[1].label.data? // "")
            | test("^(Подключиться|Отключиться|Connect|Disconnect)$"; "i"))
        | select(.[1].enabled.data? != false)
        | "\(.[0])\t\(.[1].label.data)"
    ' <<<"${layout}" | head -n 1
}

print_status() {
    local details action_id action_label connected state

    if ! find_amnezia; then
        jq -cn '{available:false, connected:false, busy:false, state:"unavailable"}'
        return 0
    fi

    details="$(action_details || true)"
    action_id="${details%%$'\t'*}"
    action_label="${details#*$'\t'}"

    connected=false
    state="disconnected"
    if [[ "${action_label}" =~ ^(Отключиться|Disconnect)$ ]]; then
        connected=true
        state="connected"
    elif [[ -z "${action_id}" || "${action_id}" == "${details}" ]]; then
        state="busy"
    fi

    jq -cn \
        --argjson connected "${connected}" \
        --arg state "${state}" \
        '{available:true, connected:$connected, busy:($state == "busy"), state:$state}'
}

toggle_vpn() {
    local details action_id
    find_amnezia || {
        printf 'AmneziaVPN is not running\n' >&2
        return 2
    }
    details="$(action_details)"
    action_id="${details%%$'\t'*}"
    [[ "${action_id}" =~ ^[0-9]+$ ]] || {
        printf 'AmneziaVPN connect/disconnect action was not found\n' >&2
        return 3
    }

    busctl --user call "${amnezia_service}" "${amnezia_menu_path}" \
        com.canonical.dbusmenu Event isvu \
        "${action_id}" clicked s "" 0 >/dev/null
}

open_amnezia() {
    if find_amnezia; then
        busctl --user call "${amnezia_service}" "${amnezia_item_path}" \
            org.kde.StatusNotifierItem Activate ii 0 0 >/dev/null
    else
        AmneziaVPN >/dev/null 2>&1 &
    fi
}

case "${1:-status}" in
    status) print_status ;;
    toggle) toggle_vpn ;;
    open) open_amnezia ;;
    *)
        printf 'usage: %s {status|toggle|open}\n' "${0##*/}" >&2
        exit 64
        ;;
esac
