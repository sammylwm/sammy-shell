#!/usr/bin/env bash

set -euo pipefail

happ_service=""
happ_item_path=""
happ_menu_path=""

find_happ() {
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
        [[ "${id}" == *'"Happ"'* ]] || continue

        menu="$(busctl --user get-property "${service}" "${path}" \
            org.kde.StatusNotifierItem Menu 2>/dev/null || true)"
        menu="${menu#*\"}"
        menu="${menu%%\"*}"
        [[ -n "${menu}" ]] || return 1

        happ_service="${service}"
        happ_item_path="${path}"
        happ_menu_path="${menu}"
        return 0
    done < <(printf '%s\n' "${registry}" | tr '"' '\n' | awk '/\/StatusNotifierItem$/')

    return 1
}

menu_layout() {
    busctl --json=short --user call -- \
        "${happ_service}" "${happ_menu_path}" \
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
        | "\(.[0])\t\(.[1].label.data)"
    ' <<<"${layout}" | head -n 1
}

print_status() {
    local details action_id action_label connected state server

    if ! find_happ; then
        jq -cn '{available:false, connected:false, busy:false, state:"unavailable", server:""}'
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

    server="$(menu_layout | jq -r '
        .. | objects
        | select(.type? == "(ia{sv}av)")
        | .data[1].label.data? // empty
        | select(test("^(Подключено|Connected)( |$)"; "i"))
    ' | head -n 1)"
    server="${server#Подключено }"
    server="${server#Connected }"

    jq -cn \
        --argjson connected "${connected}" \
        --arg state "${state}" \
        --arg server "${server}" \
        '{available:true, connected:$connected, busy:($state == "busy"), state:$state, server:$server}'
}

toggle_vpn() {
    local details action_id
    find_happ || {
        printf 'Happ is not running\n' >&2
        return 2
    }
    details="$(action_details)"
    action_id="${details%%$'\t'*}"
    [[ "${action_id}" =~ ^[0-9]+$ ]] || {
        printf 'Happ connect/disconnect action was not found\n' >&2
        return 3
    }

    busctl --user call "${happ_service}" "${happ_menu_path}" \
        com.canonical.dbusmenu Event isvu \
        "${action_id}" clicked s "" 0 >/dev/null
}

open_happ() {
    if find_happ; then
        busctl --user call "${happ_service}" "${happ_item_path}" \
            org.kde.StatusNotifierItem Activate ii 0 0 >/dev/null
    else
        happ >/dev/null 2>&1 &
    fi
}

case "${1:-status}" in
    status) print_status ;;
    toggle) toggle_vpn ;;
    open) open_happ ;;
    *)
        printf 'usage: %s {status|toggle|open}\n' "${0##*/}" >&2
        exit 64
        ;;
esac
