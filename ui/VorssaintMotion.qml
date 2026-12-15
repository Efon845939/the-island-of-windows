// SPDX-License-Identifier: GPL-3.0-or-later
// Linux adaptation of Vorssaint NotchMotionTimeline; see THIRD_PARTY.md.
import QtQuick
import "VorssaintMotion.js" as Motion

QtObject {
    id: motion
    property real targetWidth: 200
    property real targetHeight: 34
    property bool reducedMotion: false
    property real currentWidth: targetWidth
    property real currentHeight: targetHeight
    property bool running: false
    property bool ready: false
    property var widthLegs: []
    property var heightLegs: []
    property real begins: 0
    property real ends: 0
    signal planning(real reserveWidth, real reserveHeight)
    signal settled()
    onTargetWidthChanged: if (ready) Qt.callLater(retarget)
    onTargetHeightChanged: if (ready) Qt.callLater(retarget)
    Component.onCompleted: { currentWidth = targetWidth; currentHeight = targetHeight; ready = true; }
    property var driver: FrameAnimation {
        running: motion.running
        onTriggered: motion.tick(Date.now() / 1000)
    }
    function retarget() {
        const now = Date.now() / 1000;
        if (Math.abs(currentWidth - targetWidth) < 0.01 && Math.abs(currentHeight - targetHeight) < 0.01) {
            if (running) {
                currentWidth = targetWidth; currentHeight = targetHeight;
                running = false; settled();
            }
            return;
        }
        let nextW = running ? Motion.continued(widthLegs, targetWidth, now) : null;
        let nextH = running ? Motion.continued(heightLegs, targetHeight, now) : null;
        if (!nextW || !nextH) {
            nextW = [{ begin: now, from: currentWidth, to: targetWidth }];
            nextH = [{ begin: now, from: currentHeight, to: targetHeight }];
        }
        widthLegs = nextW; heightLegs = nextH;
        begins = now;
        ends = now + Motion.settlingTime(widthLegs, heightLegs, now);
        planning(Math.max(currentWidth, targetWidth) + 24, Math.max(currentHeight, targetHeight) + 12);
        if (reducedMotion) {
            currentWidth = targetWidth; currentHeight = targetHeight;
            running = false; settled();
        } else running = true;
    }
    function tick(now) {
        if (now >= ends) {
            currentWidth = targetWidth; currentHeight = targetHeight;
            running = false; settled(); return;
        }
        currentWidth = Motion.value(widthLegs, now, true);
        currentHeight = Motion.value(heightLegs, now, false);
    }
}
