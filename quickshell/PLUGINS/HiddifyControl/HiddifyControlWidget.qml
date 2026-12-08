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
    property string mode: ""
    property bool requestRunning: false
    readonly property string helperPath: pluginService ? pluginService.getPluginPath(pluginId) + "/hiddify-control.sh" : ""
    readonly property string statusText: !available ? "Hiddify не запущен" : busy ? "Переключение…" : connected ? "Подключено" : "Отключено"
    readonly property color statusColor: connected ? Theme.primary : Theme.surfaceVariantText

    function refreshStatus() {
        if (!helperPath || requestRunning)
            return;
        Proc.runCommand("hiddifyControl.status", [helperPath, "status"], (stdout, exitCode) => {
            if (exitCode !== 0)
                return;
            try {
                const status = JSON.parse(stdout.trim());
                available = status.available === true;
                connected = status.connected === true;
                busy = status.busy === true;
                mode = status.mode || "";
            } catch (error) {
                console.warn("HiddifyControl: invalid status response:", error);
            }
        }, 100);
    }

    function toggle() {
        if (requestRunning)
            return;
        if (!available) {
            openHiddify();
            ToastService.showInfo("Hiddify", "Приложение запущено — подключение станет доступно после загрузки");
            return;
        }
        if (busy) {
            ToastService.showInfo("Hiddify", "Переключение уже выполняется");
            return;
        }

        requestRunning = true;
        busy = true;
        Proc.runCommand("hiddifyControl.toggle", [helperPath, "toggle"], (stdout, exitCode) => {
            requestRunning = false;
            if (exitCode !== 0)
                ToastService.showError("Hiddify", "Не удалось переключить VPN через tray-меню");
            delayedRefresh.restart();
        });
    }

    function openHiddify() {
        if (helperPath)
            Proc.runCommand("hiddifyControl.open", [helperPath, "open"], () => refreshStatus());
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
    pillRightClickAction: () => root.openHiddify()

    ccWidgetIcon: connected ? "vpn_lock" : "vpn_lock_off"
    ccWidgetPrimaryText: "Hiddify"
    ccWidgetSecondaryText: statusText + (connected && mode !== "" ? " · " + mode : "")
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
                text: root.busy ? "…" : root.connected ? (root.mode !== "" ? root.mode : "Hiddify") : "VPN"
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
