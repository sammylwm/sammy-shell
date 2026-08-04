import QtQuick
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins

PluginComponent {
    id: root

    property var popoutService: null
    property bool available: false
    property bool connected: false
    property bool busy: false
    property string server: ""
    property bool requestRunning: false
    readonly property string helperPath: pluginService ? pluginService.getPluginPath(pluginId) + "/happ-control.sh" : ""
    readonly property string statusText: !available ? "Happ не запущен" : busy ? "Переключение…" : connected ? (server || "Подключено") : "Отключено"
    readonly property color statusColor: connected ? Theme.primary : Theme.surfaceVariantText

    function refreshStatus() {
        if (!helperPath || requestRunning)
            return;
        Proc.runCommand("happControl.status", [helperPath, "status"], (stdout, exitCode) => {
            if (exitCode !== 0)
                return;
            try {
                const status = JSON.parse(stdout.trim());
                available = status.available === true;
                connected = status.connected === true;
                busy = status.busy === true;
                server = status.server || "";
            } catch (error) {
                console.warn("HappControl: invalid status response:", error);
            }
        }, 100);
    }

    function toggle() {
        if (requestRunning)
            return;
        if (!available) {
            openHapp();
            ToastService.showInfo("Happ", "Приложение запущено — подключение станет доступно после загрузки");
            return;
        }

        requestRunning = true;
        busy = true;
        Proc.runCommand("happControl.toggle", [helperPath, "toggle"], (stdout, exitCode) => {
            requestRunning = false;
            if (exitCode !== 0)
                ToastService.showError("Happ", "Не удалось переключить VPN через tray-меню");
            delayedRefresh.restart();
        });
    }

    function openHapp() {
        if (helperPath)
            Proc.runCommand("happControl.open", [helperPath, "open"], () => refreshStatus());
    }

    Component.onCompleted: refreshStatus()

    Timer {
        interval: 2500
        running: true
        repeat: true
        onTriggered: root.refreshStatus()
    }

    Timer {
        id: delayedRefresh
        interval: 1200
        repeat: false
        onTriggered: root.refreshStatus()
    }

    pillClickAction: () => root.toggle()
    pillRightClickAction: () => root.openHapp()

    ccWidgetIcon: connected ? "vpn_lock" : "vpn_lock_off"
    ccWidgetPrimaryText: "Happ VPN"
    ccWidgetSecondaryText: statusText
    ccWidgetIsActive: connected
    onCcWidgetToggled: root.toggle()

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS

            DankIcon {
                name: root.connected ? "vpn_lock" : "vpn_lock_off"
                color: root.statusColor
                size: Theme.iconSize - 4
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledText {
                text: root.busy ? "…" : root.connected ? "Happ" : "VPN"
                color: root.statusColor
                font.pixelSize: Theme.fontSizeMedium
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: Theme.spacingXS

            DankIcon {
                name: root.connected ? "vpn_lock" : "vpn_lock_off"
                color: root.statusColor
                size: Theme.iconSize - 4
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }
}
