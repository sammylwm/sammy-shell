#!/usr/bin/env bash

set -euo pipefail

SNI_IFACE="org.kde.StatusNotifierItem"
MENU_IFACE="com.canonical.dbusmenu"

item_service=""
item_path=""
menu_path=""

# Strips busctl's typed output, e.g. `s "value"` / `o "/path"` -> `value` / `/path`.
unquote() {
    local value="$1"
    value="${value#*\"}"
    value="${value%\"}"
    printf '%s' "${value}"
}

sni_property() {
    busctl --user get-property "${item_service}" "${item_path}" "${SNI_IFACE}" "$1" 2>/dev/null || true
}

find_hiddify() {
    local registry entry service path title icon id

    registry="$(busctl --user get-property \
        org.kde.StatusNotifierWatcher \
        /StatusNotifierWatcher \
        org.kde.StatusNotifierWatcher \
        RegisteredStatusNotifierItems 2>/dev/null || true)"

    while IFS= read -r entry; do
        [[ -n "${entry}" ]] || continue
        [[ "${entry}" == */* ]] || continue
        service="${entry%%/*}"
        path="/${entry#*/}"

        item_service="${service}"
        item_path="${path}"

        title="$(unquote "$(sni_property Title)")"
        icon="$(unquote "$(sni_property IconName)")"
        id="$(unquote "$(sni_property Id)")"

        if [[ "${title,,}" == *hiddify* || "${icon,,}" == *hiddify* || "${id,,}" == *hiddify* ]]; then
            menu_path="$(unquote "$(sni_property Menu)")"
            return 0
        fi
    done < <(printf '%s\n' "${registry}" | tr '"' '\n' | awk '/\//')

    item_service=""
    item_path=""
    menu_path=""
    return 1
}

menu_layout() {
    [[ -n "${menu_path}" ]] || return 1
    busctl --json=short --user call -- \
        "${item_service}" "${menu_path}" "${MENU_IFACE}" \
        GetLayout iias 0 -1 0 2>/dev/null
}

# Emits one JSON object per actionable menu entry: id, label, toggled.
menu_items() {
    local layout
    layout="$(menu_layout)" || return 1
    jq -c '
        .. | objects
        | select(.type? == "(ia{sv}av)")
        | .data
        | {
            id: .[0],
            label: (.[1].label.data? // ""),
            kind: (.[1].type.data? // ""),
            enabled: (.[1].enabled.data? // true),
            submenu: (.[1]["children-display"].data? // ""),
            toggled: (.[1]["toggle-state"].data? // -1) == 1
        }
    ' <<<"${layout}"
}

# Prints "<id>\t<action>" where action is connect|disconnect|busy.
find_action() {
    menu_items | jq -rs '
        map(select(.kind != "separator" and .submenu == "" and .enabled))
        | map(. + {
            action: (
                if (.label | test("^(Отключ|Отключиться|Disconnect)"; "i")) then "disconnect"
                elif (.label | test("^(Подключ|Подключиться|Connect)"; "i")) then "connect"
                elif (.label | test("^(Отмен|Подключение|Отключение|Connecting|Disconnecting|Cancel)"; "i")) then "busy"
                else "" end
            )
        })
        | map(select(.action != ""))
        | first // empty
        | "\(.id)\t\(.action)"
    '
}

current_mode() {
    menu_items | jq -rs '
        map(select(.toggled and .submenu == ""))
        | first
        | .label // ""
    '
}

print_status() {
    local action_details action_id action available connected busy state mode

    if ! find_hiddify; then
        jq -cn '{available:false, connected:false, busy:false, state:"unavailable", mode:""}'
        return 0
    fi

    action_details="$(find_action || true)"
    action_id="${action_details%%$'\t'*}"
    action="${action_details#*$'\t'}"
    [[ "${action_details}" == *$'\t'* ]] || action=""

    available=true
    connected=false
    busy=false
    state="disconnected"
    case "${action}" in
        disconnect)
            connected=true
            state="connected"
            ;;
        connect) state="disconnected" ;;
        busy)
            busy=true
            state="busy"
            ;;
        *) state="unknown" ;;
    esac

    mode="$(current_mode || true)"

    jq -cn \
        --argjson available "${available}" \
        --argjson connected "${connected}" \
        --argjson busy "${busy}" \
        --arg state "${state}" \
        --arg mode "${mode}" \
        '{available:$available, connected:$connected, busy:$busy, state:$state, mode:$mode}'
}

toggle_vpn() {
    local action_details action_id action

    find_hiddify || {
        printf 'Hiddify is not running\n' >&2
        return 2
    }

    action_details="$(find_action || true)"
    action_id="${action_details%%$'\t'*}"
    action="${action_details#*$'\t'}"
    [[ -n "${action_details}" ]] || action=""

    if [[ "${action}" == "busy" ]]; then
        printf 'Hiddify is already switching\n' >&2
        return 4
    fi
    [[ "${action_id}" =~ ^[0-9]+$ ]] || {
        printf 'Hiddify connect/disconnect action was not found\n' >&2
        return 3
    }

    busctl --user call "${item_service}" "${menu_path}" "${MENU_IFACE}" \
        Event isvu "${action_id}" clicked s "" 0 >/dev/null
}

open_hiddify() {
    if find_hiddify && [[ -n "${item_path}" ]]; then
        busctl --user call "${item_service}" "${item_path}" \
            "${SNI_IFACE}" Activate ii 0 0 >/dev/null 2>&1 && return 0
    fi
    hiddify >/dev/null 2>&1 &
}

case "${1:-status}" in
    status) print_status ;;
    toggle) toggle_vpn ;;
    open) open_hiddify ;;
    *)
        printf 'usage: %s {status|toggle|open}\n' "${0##*/}" >&2
        exit 64
        ;;
esac
