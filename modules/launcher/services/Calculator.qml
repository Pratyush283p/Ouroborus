pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root

    property string expression: ""
    property string rawResult: ""
    property string error: ""
    readonly property bool busy: delay.running || evaluator.running

    function evaluate(value: string): void {
        value = value.trim();
        if (value === root.expression)
            return;
        root.expression = value;
        root.rawResult = "";
        root.error = "";
        delay.stop();
        if (evaluator.running)
            evaluator.running = false;
        if (value)
            delay.restart();
    }

    function openGui(): void {
        Hypr.dispatch(Hypr.usingLua
            ? 'hl.dsp.exec_cmd("qalculate-qt", {float=true, center=true, size={460, 520}})'
            : "exec [float; center; size 460 520] qalculate-qt");
    }

    Timer {
        id: delay

        interval: 150
        onTriggered: {
            if (evaluator.running) {
                restart();
                return;
            }
            evaluator.request = root.expression;
            evaluator.command = ["qalc", "-t", "-m", "1500", "--", evaluator.request];
            evaluator.running = true;
        }
    }

    Process {
        id: evaluator

        property string request

        stdout: StdioCollector {
            id: output
        }
        stderr: StdioCollector {
            id: errors
        }
        onExited: code => {
            if (request !== root.expression || delay.running)
                return;
            if (code === 0)
                root.rawResult = output.text.trim();
            else
                root.error = errors.text.trim() || "Calculation failed";
        }
    }
}
