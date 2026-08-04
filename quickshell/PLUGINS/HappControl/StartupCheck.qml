import QtQuick
import qs.Common

QtObject {
    function check(done) {
        Proc.runCommand("happControl.dependencies", ["sh", "-c", "command -v happ >/dev/null && command -v busctl >/dev/null && command -v jq >/dev/null"], (stdout, exitCode) => {
            if (exitCode === 0) {
                done(null);
                return;
            }
            done({
                "title": "Happ VPN Control dependencies are missing",
                "details": "Install happ, busctl (systemd) and jq, then enable the plugin again."
            });
        });
    }
}
