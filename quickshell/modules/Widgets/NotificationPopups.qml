pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications

// Manages notification state, history, and rightmost-screen toast popups.
Item {
    id: notifRoot

    property var activeNotifs: []
    property var history: []
    property int unreadCount: 0
    property bool dnd: false
    property int _historySeq: 0
    property int _wrapperSeq: 0
    property var _wrappersByUid: ({})

    // Keyed active toast list preserving per-toast delegate state.
    ListModel { id: activeModel }

    // Builds the content-collapsing key for a notification.
    function _dedupKey(notif) {
        return notif.appName + "\u0000" + notif.summary;
    }

    // Rebuilds activeNotifs array from activeModel and wrapper map.
    function _syncActiveArray() {
        const list = [];
        for (let i = 0; i < activeModel.count; i++) {
            const w = _wrappersByUid[activeModel.get(i).uid];
            if (w) list.push(w);
        }
        activeNotifs = list;
    }

    // Looks up the active toast wrapper for a stable wrapper UID.
    function wrapperByUid(uid) {
        return _wrappersByUid[uid] || null;
    }

    // Sanitizes notification body markup to safe basic formatting tags only.
    function sanitizeBody(raw) {
        if (!raw) return "";
        return String(raw)
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/&lt;(\/?(?:b|i|u))&gt;/gi, "<$1>")
            .replace(/&lt;br\s*\/?&gt;/gi, "<br/>");
    }

    // Tracks a notification, collapsing duplicates and updating history.
    function receiveNotification(notif) {
        if (notifRoot.dnd) {
            const key = _dedupKey(notif);
            if (history.length > 0 && history[0].dedupKey === key) {
                const newTop = Object.assign({}, history[0], {
                    notifId: notif.id,
                    body: notif.body,
                    urgency: notif.urgency,
                    count: history[0].count + 1,
                    time: Date.now()
                });
                history = [newTop].concat(history.slice(1));
            } else {
                _historySeq += 1;
                const snap = {
                    key: _historySeq,
                    notifId: notif.id,
                    dedupKey: key,
                    appName: notif.appName,
                    summary: notif.summary,
                    body: notif.body,
                    urgency: notif.urgency,
                    time: Date.now(),
                    count: 1
                };
                history = [snap].concat(history).slice(0, 50);
            }
            unreadCount += 1;
            return;
        }
        for (let i = 0; i < activeModel.count; i++) {
            const uid = activeModel.get(i).uid;
            const existing = _wrappersByUid[uid];
            if (!existing) continue;
            const idx = existing.notifs.findIndex(function(n) { return n.id === notif.id; });
            if (idx !== -1) {
                const newNotifs = existing.notifs.slice();
                if (newNotifs[idx] !== notif) {
                    notif.closed.connect(function() { notifRoot.removeNotif(notif); });
                }
                const wasPrimary = (newNotifs[idx] === existing.primary);
                newNotifs[idx] = notif;
                const nextRev = (existing.revision || 1) + 1;
                const nextKey = _dedupKey(notif);
                const replaced = Object.assign({}, existing, {
                    key: nextKey,
                    notifs: newNotifs,
                    primary: wasPrimary ? notif : existing.primary,
                    revision: nextRev
                });
                const mapCopy = Object.assign({}, _wrappersByUid);
                mapCopy[uid] = replaced;
                _wrappersByUid = mapCopy;
                activeModel.setProperty(i, "revision", nextRev);
                _syncActiveArray();
                const histIdx = history.findIndex(function(h) { return h.notifId === notif.id; });
                if (histIdx !== -1) {
                    const nextHist = history.slice();
                    nextHist[histIdx] = Object.assign({}, history[histIdx], {
                        dedupKey: nextKey,
                        appName: notif.appName,
                        summary: notif.summary,
                        body: notif.body,
                        urgency: notif.urgency,
                        time: Date.now()
                    });
                    history = nextHist;
                }
                return;
            }
        }

        notif.closed.connect(function() { notifRoot.removeNotif(notif); });

        const key = _dedupKey(notif);
        const lastIdx = activeModel.count - 1;
        const lastUid = lastIdx >= 0 ? activeModel.get(lastIdx).uid : -1;
        const last = lastUid >= 0 ? _wrappersByUid[lastUid] : null;
        if (last && last.key === key) {
            const nextCount = last.count + 1;
            const nextRev = (last.revision || 1) + 1;
            const updated = {
                uid: last.uid,
                key: key,
                count: nextCount,
                revision: nextRev,
                notifs: last.notifs.concat([notif]),
                primary: notif
            };
            const mapCopy = Object.assign({}, _wrappersByUid);
            mapCopy[last.uid] = updated;
            _wrappersByUid = mapCopy;
            activeModel.setProperty(lastIdx, "count", nextCount);
            activeModel.setProperty(lastIdx, "revision", nextRev);
        } else {
            _wrapperSeq += 1;
            const uid = _wrapperSeq;
            const created = {
                uid: uid,
                key: key,
                count: 1,
                revision: 1,
                notifs: [notif],
                primary: notif
            };
            const mapCopy = Object.assign({}, _wrappersByUid);
            mapCopy[uid] = created;
            _wrappersByUid = mapCopy;
            activeModel.append({ uid: uid, count: 1, revision: 1 });
        }
        _syncActiveArray();

        if (history.length > 0 && history[0].dedupKey === key) {
            const newTop = Object.assign({}, history[0], {
                notifId: notif.id,
                body: notif.body,
                urgency: notif.urgency,
                count: history[0].count + 1,
                time: Date.now()
            });
            history = [newTop].concat(history.slice(1));
        } else {
            _historySeq += 1;
            const snap = {
                key: _historySeq,
                notifId: notif.id,
                dedupKey: key,
                appName: notif.appName,
                summary: notif.summary,
                body: notif.body,
                urgency: notif.urgency,
                time: Date.now(),
                count: 1
            };
            history = [snap].concat(history).slice(0, 50);
        }

        unreadCount += 1;
    }

    // Dismisses every notification grouped inside a toast wrapper.
    function dismissWrapper(wrapper) {
        if (!wrapper || !wrapper.notifs) return;
        wrapper.notifs.slice().forEach(function(n) { n.dismiss(); });
    }

    // Expires every notification grouped inside a toast wrapper.
    function expireWrapper(wrapper) {
        if (!wrapper || !wrapper.notifs) return;
        wrapper.notifs.slice().forEach(function(n) { n.expire(); });
    }

    // Removes a closed notification from its wrapper and drops empty ones.
    function removeNotif(notif) {
        const mapCopy = Object.assign({}, _wrappersByUid);
        let changed = false;
        for (let i = activeModel.count - 1; i >= 0; i--) {
            const uid = activeModel.get(i).uid;
            const w = mapCopy[uid];
            if (!w) {
                activeModel.remove(i, 1);
                changed = true;
                continue;
            }
            const filtered = w.notifs.filter(function(n) { return n !== notif; });
            if (filtered.length === w.notifs.length) continue;
            changed = true;
            if (filtered.length === 0) {
                delete mapCopy[uid];
                activeModel.remove(i, 1);
            } else {
                const nextRev = (w.revision || 1) + 1;
                mapCopy[uid] = Object.assign({}, w, {
                    notifs: filtered,
                    count: filtered.length,
                    revision: nextRev,
                    primary: filtered[filtered.length - 1]
                });
                activeModel.setProperty(i, "count", filtered.length);
                activeModel.setProperty(i, "revision", nextRev);
            }
        }
        if (changed) {
            _wrappersByUid = mapCopy;
            _syncActiveArray();
        }
    }

    // Removes one entry from session notification history by key.
    function removeHistoryEntry(key) {
        history = history.filter(function(h) { return h.key !== key; });
    }

    // Clears all entries from session notification history.
    function clearHistory() {
        history = [];
    }

    // Resets the unread notification counter.
    function markHistoryRead() {
        unreadCount = 0;
    }

    // Recreates the overlay PanelWindow whenever rightmostScreen changes.
    function _syncTargetScreen() {
        const target = root.rightmostScreen;
        if (notifWindowLoader._lockedScreen === target && notifWindowLoader.active === (target !== null)) {
            return;
        }
        notifWindowLoader.active = false;
        notifWindowLoader._lockedScreen = target;
        if (target) notifWindowLoader.active = true;
    }

    Component.onCompleted: _syncTargetScreen()

    Connections {
        target: root
        function onRightmostScreenChanged() { notifRoot._syncTargetScreen(); }
    }

    Loader {
        id: notifWindowLoader
        property var _lockedScreen: null
        active: false
        sourceComponent: Component {
            PanelWindow {
                id: notifWindow
                screen: notifWindowLoader._lockedScreen

                readonly property real screenScale: (root.screenScaleFor && notifWindow.screen) ? root.screenScaleFor(notifWindow.screen) : 1.0
                readonly property string barEdge: (root.barEdgeFor && notifWindow.screen) ? root.barEdgeFor(notifWindow.screen) : "top"
                readonly property int barThickness: (root.barHeightFor && notifWindow.screen) ? Math.round(root.barHeightFor(notifWindow.screen)) : 34
                readonly property int cardWidth: Math.round(380 / screenScale)
                readonly property int topOffset: (barEdge === "top" ? barThickness : 0) + Math.round(8 / screenScale)
                readonly property int rightOffset: (barEdge === "right" ? barThickness : 0) + Math.round(8 / screenScale)
                readonly property int maxStackH: Math.max(200, (notifWindow.screen ? notifWindow.screen.height : 1080) - topOffset - Math.round(16 / screenScale))

                anchors { top: true; right: true }
                implicitWidth: cardWidth + rightOffset + Math.round(8 / screenScale)
                implicitHeight: Math.min(contentCol.implicitHeight + topOffset + Math.round(8 / screenScale), maxStackH + topOffset)
                visible: activeModel.count > 0

                WlrLayershell.layer: WlrLayershell.Overlay
                WlrLayershell.namespace: "quickshell-notifications"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                color: "transparent"

                Flickable {
                    anchors {
                        top: parent.top; right: parent.right
                        topMargin: notifWindow.topOffset
                        rightMargin: notifWindow.rightOffset
                    }
                    width: notifWindow.cardWidth
                    height: Math.min(contentCol.implicitHeight, notifWindow.maxStackH)
                    contentWidth: width
                    contentHeight: contentCol.implicitHeight
                    clip: true
                    interactive: contentHeight > height

                    Column {
                        id: contentCol
                        width: notifWindow.cardWidth
                        spacing: Math.round(8 / notifWindow.screenScale)

                        Repeater {
                            model: activeModel

                            delegate: Item {
                                id: toastWrap
                                required property int uid
                                required property int count
                                required property int revision
                                readonly property var wrapper: {
                                    const _ = revision;
                                    return notifRoot.wrapperByUid(uid);
                                }
                                readonly property var notif: wrapper ? wrapper.primary : null
                                readonly property bool isCritical: notif !== null && notif.urgency === NotificationUrgency.Critical
                                readonly property bool isNormal: notif !== null && notif.urgency === NotificationUrgency.Normal
                                onRevisionChanged: if (!toastHover.hovered && autoTimer.timeout > 0) autoTimer.restart()

                                width: notifWindow.cardWidth
                                height: toastCard.height

                                // Auto-expires toast unless hovered.
                                Timer {
                                    id: autoTimer
                                    readonly property double timeout: {
                                        if (!toastWrap.notif) return 0;
                                        const t = toastWrap.notif.expireTimeout;
                                        if (t === 0) return 0;
                                        if (t > 0) return t;
                                        if (toastWrap.isCritical) return 15000;
                                        return toastWrap.isNormal ? 8000 : 5000;
                                    }
                                    interval: Math.max(1, timeout)
                                    running: timeout > 0
                                    onTriggered: notifRoot.expireWrapper(toastWrap.wrapper)
                                }

                            HoverHandler {
                                id: toastHover
                                onHoveredChanged: {
                                    if (hovered) autoTimer.stop();
                                    else if (autoTimer.timeout > 0) autoTimer.restart();
                                }
                            }

                            Rectangle {
                                id: toastCard
                                width: parent.width
                                height: cardContent.implicitHeight + 24
                                radius: root.sharpCorners ? 0 : 10
                                clip: true

                                color: (toastWrap.isCritical || toastWrap.isNormal)
                                    ? (root.vibe ? root.vibe.surfaceContainerHigh : "#1f2230")
                                    : (root.vibe ? root.vibe.surfaceContainer : "#181B24")

                                // Blends urgent border tint back to accent.
                                readonly property color calmBorderColor: (root.vibe && root.vibe.accent) ? root.vibe.accent : "#8EA6FF"
                                readonly property color urgentBorderColor: toastWrap.isCritical
                                    ? (root.vibe ? root.vibe.danger : "#f38ba8")
                                    : (root.vibe ? root.vibe.warning : "#f9e2af")
                                property real urgencyBlend: (toastWrap.isCritical || toastWrap.isNormal) ? 1.0 : 0.0
                                border.color: Qt.rgba(
                                    calmBorderColor.r + (urgentBorderColor.r - calmBorderColor.r) * urgencyBlend,
                                    calmBorderColor.g + (urgentBorderColor.g - calmBorderColor.g) * urgencyBlend,
                                    calmBorderColor.b + (urgentBorderColor.b - calmBorderColor.b) * urgencyBlend,
                                    calmBorderColor.a + (urgentBorderColor.a - calmBorderColor.a) * urgencyBlend
                                )
                                border.width: 1

                                SequentialAnimation {
                                    id: urgencyFadeAnim
                                    running: toastWrap.isCritical || toastWrap.isNormal
                                    PauseAnimation { duration: toastWrap.isCritical ? 6000 : 4000 }
                                    NumberAnimation {
                                        target: toastCard
                                        property: "urgencyBlend"
                                        from: 1.0
                                        to: 0.0
                                        duration: 1500
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                GlassSheen {
                                    highlight: root.vibe ? root.vibe.sheenHighlight : Qt.rgba(1, 1, 1, 0.10)
                                    shadow: root.vibe ? root.vibe.sheenShadow : Qt.rgba(0, 0, 0, 0.10)
                                }

                                ColumnLayout {
                                    id: cardContent
                                    anchors {
                                        left: parent.left; right: parent.right; top: parent.top
                                        margins: 12
                                    }
                                    spacing: 4

                                    // App name and dismiss icon row.
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            text: toastWrap.notif ? toastWrap.notif.appName : ""
                                            font.pixelSize: 11
                                            font.family: (root.vibe && root.vibe.fontBody) ? root.vibe.fontBody : "Inter"
                                            color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                                            Layout.fillWidth: true
                                            Layout.minimumWidth: 0
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: "✕"
                                            font.pixelSize: 13
                                            color: closeHov.hovered
                                                ? (root.vibe ? root.vibe.text : "#EEEEF2")
                                                : (root.vibe ? root.vibe.textMuted : "#6E6D82")
                                            Layout.alignment: Qt.AlignVCenter
                                            Behavior on color { ColorAnimation { duration: 100 } }
                                            HoverHandler { id: closeHov; cursorShape: Qt.PointingHandCursor }
                                            TapHandler { onTapped: notifRoot.dismissWrapper(toastWrap.wrapper) }
                                        }
                                    }

                                    // Summary with collapsed repeat count.
                                    Text {
                                        text: toastWrap.notif
                                            ? ((toastWrap.count > 1 ? "[" + toastWrap.count + "] " : "") + toastWrap.notif.summary)
                                            : ""
                                        font.pixelSize: 14
                                        font.bold: true
                                        font.family: (root.vibe && root.vibe.fontHeading) ? root.vibe.fontHeading : "Manrope"
                                        color: root.vibe ? root.vibe.text : "#EEEEF2"
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        elide: Text.ElideRight
                                    }

                                    // Sanitized styled body clamped to 3 lines.
                                    Text {
                                        visible: toastWrap.notif !== null && toastWrap.notif.body !== ""
                                        text: toastWrap.notif ? notifRoot.sanitizeBody(toastWrap.notif.body) : ""
                                        textFormat: Text.StyledText
                                        font.pixelSize: 12
                                        font.family: (root.vibe && root.vibe.fontBody) ? root.vibe.fontBody : "Inter"
                                        color: root.vibe ? root.vibe.textMuted : "#9E9DB3"
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        wrapMode: Text.WordWrap
                                        maximumLineCount: 3
                                        elide: Text.ElideRight
                                    }

                                    // Notification action buttons row.
                                    RowLayout {
                                        visible: toastWrap.notif !== null
                                            && toastWrap.notif.actions
                                            && toastWrap.notif.actions.length > 0
                                        Layout.fillWidth: true
                                        Layout.topMargin: 4
                                        spacing: 8

                                        Repeater {
                                            model: toastWrap.notif ? toastWrap.notif.actions : null

                                            delegate: Rectangle {
                                                id: actionBtn
                                                required property var modelData
                                                Layout.preferredHeight: 22
                                                Layout.preferredWidth: Math.max(60, actLabel.implicitWidth + 16)
                                                radius: root.sharpCorners ? 0 : 6
                                                color: {
                                                    const base = root.vibe ? root.vibe.surfaceContainerHigh : "#242740";
                                                    if (actTap.pressed) return Qt.tint(base, root.vibe ? root.vibe.activeOverlay : Qt.rgba(1, 1, 1, 0.16));
                                                    if (actHov.hovered) return Qt.tint(base, root.vibe ? root.vibe.hoverOverlay : Qt.rgba(1, 1, 1, 0.08));
                                                    return base;
                                                }
                                                border.color: (root.vibe && root.vibe.accent) ? root.vibe.accent : "#8EA6FF"
                                                border.width: 1
                                                Behavior on color { ColorAnimation { duration: 100 } }

                                                Text {
                                                    id: actLabel
                                                    anchors.centerIn: parent
                                                    text: actionBtn.modelData.text
                                                    font.pixelSize: 11
                                                    font.family: (root.vibe && root.vibe.fontBody) ? root.vibe.fontBody : "Inter"
                                                    color: root.vibe ? root.vibe.text : "#EEEEF2"
                                                }

                                                HoverHandler { id: actHov; cursorShape: Qt.PointingHandCursor }
                                                TapHandler {
                                                    id: actTap
                                                    onTapped: {
                                                        actionBtn.modelData.invoke();
                                                        notifRoot.dismissWrapper(toastWrap.wrapper);
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Slides and scales the toast in on creation.
                                opacity: 0
                                x: 32
                                scale: 0.96
                                transformOrigin: Item.Right

                                Component.onCompleted: enterAnim.start()

                                ParallelAnimation {
                                    id: enterAnim
                                    NumberAnimation {
                                        target: toastCard; property: "opacity"
                                        from: 0; to: 1
                                        duration: root.easing ? root.easing.standardDecelTime : 250
                                        easing.bezierCurve: root.easing ? root.easing.standardDecel : [0, 0, 0, 1, 1, 1]
                                    }
                                    NumberAnimation {
                                        target: toastCard; property: "x"
                                        from: 32; to: 0
                                        duration: root.easing ? root.easing.standardDecelTime : 250
                                        easing.bezierCurve: root.easing ? root.easing.standardDecel : [0, 0, 0, 1, 1, 1]
                                    }
                                    NumberAnimation {
                                        target: toastCard; property: "scale"
                                        from: 0.96; to: 1
                                        duration: root.easing ? root.easing.standardDecelTime : 250
                                        easing.bezierCurve: root.easing ? root.easing.standardDecel : [0, 0, 0, 1, 1, 1]
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
}
