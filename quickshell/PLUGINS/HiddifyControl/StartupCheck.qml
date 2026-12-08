import QtQuick
import qs.Common
import qs.Services
import qs.Modules.Plugins

QtObject {
    function check(done) {
        Proc.runCommand("hiddifyControl.dependencies", ["sh", "-c", "command -v hiddify >/dev/null && command -v busctl >/dev/null && command -v jq >/dev/null"], (stdout, exitCode) => {
            if (exitCode === 0) {
                done(null);
                return;
            }
            done({
                "title": "Hiddify VPN Control dependencies are missing",
                "details": "Install hiddify, busctl (systemd) and jq, then enable the plugin again."
            });
        });
    }
}
