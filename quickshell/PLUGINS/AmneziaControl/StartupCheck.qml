import QtQuick
import qs.Common

QtObject {
    function check(done) {
        Proc.runCommand("amneziaControl.dependencies", ["sh", "-c", "command -v AmneziaVPN >/dev/null && command -v busctl >/dev/null && command -v jq >/dev/null"], (stdout, exitCode) => {
            if (exitCode === 0) {
                done(null);
                return;
            }
            done({
                "title": "Amnezia VPN Control dependencies are missing",
                "details": "Install AmneziaVPN, busctl (systemd) and jq, then enable the plugin again."
            });
        });
    }
}
