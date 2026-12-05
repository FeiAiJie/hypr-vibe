// SDDM greeter UI with kanji date, vibe colors, and login ripple shader.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import "components"

Rectangle {
    id: container
    width: 1920
    height: 1080
    color: config.backgroundColor || "#080810"
    focus: !loginState.visible

    property int userIndex: (typeof userModel !== "undefined" && userModel.lastIndex >= 0) ? userModel.lastIndex : 0
    property int sessionIndex: (typeof sessionModel !== "undefined" && sessionModel.lastIndex >= 0) ? sessionModel.lastIndex : 0
    property bool isLoggingIn: false
    property string authMessage: ""

    property vector2d loginRippleOrigin: Qt.vector2d(0.5, 0.5)
    property real loginRippleProgress: 1.1

    // Starts the login ripple shader centered on the login button.
    function triggerLoginRipple() {
        const center = loginButton.mapToItem(container, loginButton.width / 2, loginButton.height / 2);
        const w = Math.max(container.width, 1);
        const h = Math.max(container.height, 1);
        loginRippleOrigin = Qt.vector2d(center.x / w, center.y / h);
        loginRippleAnim.restart();
    }

    property string uiFont: config.fontFamily || "Noto Serif CJK JP"
    property string iconFontFamily: config.iconFontFamily || "Symbols Nerd Font"

    // Converts a 0-99 integer into Japanese kanji numerals.
    function toKanjiNum(n) {
        const d = ["〇", "一", "二", "三", "四", "五", "六", "七", "八", "九"];
        if (n === 0) return "〇";
        if (n < 10) return d[n];
        if (n === 10) return "十";
        if (n < 20) return "十" + d[n - 10];
        const t = Math.floor(n / 10);
        const o = n % 10;
        return d[t] + "十" + (o > 0 ? d[o] : "");
    }

    // Converts each digit of a calendar year into kanji.
    function toKanjiYear(y) {
        const d = ["〇", "一", "二", "三", "四", "五", "六", "七", "八", "九"];
        const s = y.toString();
        let result = "";
        for (let i = 0; i < s.length; i++) result += d[parseInt(s[i], 10)];
        return result;
    }

    // Formats the given date as a Japanese kanji date and weekday string.
    function kanjiDate(now) {
        const dt = now || new Date();
        const wd = ["日", "月", "火", "水", "木", "金", "土"][dt.getDay()];
        return container.toKanjiYear(dt.getFullYear()) + "年" +
               container.toKanjiNum(dt.getMonth() + 1) + "月" +
               container.toKanjiNum(dt.getDate()) + "日" +
               "（" + wd + "）";
    }

    // Refreshes the displayed date once per minute.
    property var _dateNow: new Date()
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: container._dateNow = new Date()
    }

    // Normalizes desktop session or user display names.
    function cleanName(name) {
        if (!name) return "";
        let s = name.toString();
        if (s.endsWith("/")) s = s.substring(0, s.length - 1);
        if (s.indexOf("/") !== -1) s = s.substring(s.lastIndexOf("/") + 1);
        if (s.indexOf(".desktop") !== -1) s = s.substring(0, s.indexOf(".desktop"));
        s = s.replace(/[-_]/g, " ");
        return s.charAt(0).toUpperCase() + s.slice(1);
    }

    // Submits selected user, password, and session to SDDM.
    function doLogin() {
        if (!loginState.visible || container.isLoggingIn) return;
        container.authMessage = "";
        container.triggerLoginRipple();

        let user = "";
        if (typeof userModel !== "undefined" && userModel.count > 0) {
            let idx = container.userIndex;
            if (idx < 0 || idx >= userModel.count) idx = 0;
            const edit = userModel.data(userModel.index(idx, 0), Qt.EditRole);
            const nameRole = userModel.data(userModel.index(idx, 0), Qt.UserRole + 1);
            const display = userModel.data(userModel.index(idx, 0), Qt.DisplayRole);
            user = edit ? edit.toString() : (nameRole ? nameRole.toString() : (display ? display.toString() : ""));
        }
        if (!user || user === "" || user === "User") user = sddm.lastUser;
        if (!user && typeof userModel !== "undefined" && userModel.count > 0) {
            const firstEdit = userModel.data(userModel.index(0, 0), Qt.EditRole);
            user = firstEdit ? firstEdit.toString() : "";
        }
        if (!user) return;

        container.isLoggingIn = true;
        const pass = passwordField.text;
        let sess = container.sessionIndex;
        if (typeof sessionModel !== "undefined") {
            if (sess < 0 || sess >= sessionModel.count) sess = 0;
        } else {
            sess = 0;
        }

        sddm.login(user.trim(), pass, sess);
        loginTimeout.restart();
    }

    // Recovers the login form if PAM stalls without emitting a result.
    Timer {
        id: loginTimeout
        interval: 20000
        onTriggered: {
            container.isLoggingIn = false;
            container.authMessage = "Authentication timed out";
        }
    }

    // Handles SDDM authentication outcomes and PAM status messages.
    Connections {
        target: sddm
        function onLoginFailed() {
            container.isLoggingIn = false;
            loginTimeout.stop();
            passwordField.text = "";
            if (!loginState.visible) return;
            loginState.isError = true;
            shakeAnimation.start();
            passwordField.forceActiveFocus();
        }
        function onLoginSucceeded() {
            loginTimeout.stop();
            passwordField.text = "";
            container.authMessage = "";
        }
        function onErrorMessage(msg) {
            container.authMessage = msg || "";
        }
        function onInformationMessage(msg) {
            container.authMessage = msg || "";
        }
    }

    // Theme palette and optional wallpaper auto-accent extraction.
    property bool autoColorEnabled: config.autoColor === "true"
    property color extractedAccent: config.accentColor || "#89dceb"
    property color baseColor: config.backgroundColor || "#080810"
    property color surfaceColor: Qt.lighter(baseColor, 1.3)
    property color surfaceVariantColor: Qt.lighter(baseColor, 1.6)
    property bool uiReady: !autoColorEnabled || colorExtractor.processed || backgroundImage.status === Image.Error

    Timer {
        id: colorDelay
        interval: 1000
        repeat: true
        running: container.autoColorEnabled && backgroundImage.status === Image.Ready && !colorExtractor.processed
        onTriggered: colorExtractor.requestPaint()
    }

    // Extracts a vibrant accent hue from backgroundImage when enabled.
    Canvas {
        id: colorExtractor
        width: 60; height: 60
        x: -100; y: -100
        z: -1
        visible: container.autoColorEnabled
        renderTarget: Canvas.Image
        property bool processed: false
        property int retries: 0

        onPaint: {
            if (!container.autoColorEnabled || processed) return;
            const ctx = getContext("2d");
            const res = 60;
            ctx.clearRect(0, 0, res, res);
            ctx.drawImage(backgroundImage, 0, 0, res, res);
            const imgData = ctx.getImageData(0, 0, res, res).data;
            if (!imgData || imgData.length === 0) return;

            const histogram = new Array(36).fill(0);
            const sampleColors = new Array(36).fill(null);
            let vibrantFound = false;
            let pixelSum = 0;
            for (let p = 0; p < imgData.length; p++) pixelSum += imgData[p];
            if (pixelSum === 0) {
                retries++;
                if (retries > 3) { container.extractedAccent = config.accentColor || "#D0D0D0"; processed = true; }
                return;
            }
            retries = 0;

            for (let i = 0; i < imgData.length; i += 4) {
                const r = imgData[i] / 255, g = imgData[i + 1] / 255, b = imgData[i + 2] / 255;
                const pCol = Qt.rgba(r, g, b, 1.0);
                if (pCol.hsvSaturation > 0.3 && pCol.hsvValue > 0.15) {
                    const h = pCol.hsvHue * 360;
                    if (h < 0) continue;
                    const bIdx = Math.floor(h / 10) % 36;
                    const weight = pCol.hsvSaturation * pCol.hsvValue;
                    histogram[bIdx] += weight;
                    if (!sampleColors[bIdx] || weight > (sampleColors[bIdx].hsvSaturation * sampleColors[bIdx].hsvValue))
                        sampleColors[bIdx] = pCol;
                    vibrantFound = true;
                }
            }

            if (!vibrantFound) {
                let totalBrightness = 0;
                const pixelCount = imgData.length / 4;
                for (let k = 0; k < imgData.length; k += 4) {
                    totalBrightness += (0.299 * imgData[k] / 255 + 0.587 * imgData[k + 1] / 255 + 0.114 * imgData[k + 2] / 255);
                }
                container.extractedAccent = (totalBrightness / pixelCount) < 0.5 ? "#D0D0D0" : "#404040";
                processed = true;
                return;
            }

            if (histogram[35] > 0) {
                if (!sampleColors[0] || (sampleColors[35] &&
                    (sampleColors[35].hsvSaturation * sampleColors[35].hsvValue) > (sampleColors[0].hsvSaturation * sampleColors[0].hsvValue))) {
                    sampleColors[0] = sampleColors[35];
                }
                histogram[0] += histogram[35];
            }
            let maxCount = -1, winnerIdx = -1;
            for (let j = 0; j < 35; j++) {
                if (histogram[j] > maxCount) { maxCount = histogram[j]; winnerIdx = j; }
            }
            if (winnerIdx !== -1 && sampleColors[winnerIdx]) {
                const finalColor = sampleColors[winnerIdx];
                const fh = finalColor.hsvHue;
                const s = Math.max(0.35, Math.min(0.55, finalColor.hsvSaturation * 0.9));
                container.extractedAccent = Qt.hsva(fh, s, 0.95, 1.0);
            }
            processed = true;
        }
    }

    Connections {
        target: backgroundImage
        function onStatusChanged() {
            if (container.autoColorEnabled && backgroundImage.status === Image.Ready) {
                colorExtractor.processed = false;
            }
        }
    }

    // Composited backdrop holding cropped wallpaper, blur, and dim scrim.
    Item {
        id: backdropLayer
        anchors.fill: parent

        Image {
            id: backgroundImage
            source: config.background || ""
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
        }

        MultiEffect {
            id: backgroundBlur
            anchors.fill: parent
            source: backgroundImage
            blurEnabled: true
            blur: loginState.visible ? 1.0 : 0.0
            opacity: loginState.visible ? 1.0 : 0.0
            visible: opacity > 0
            autoPaddingEnabled: false
            Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }
            Behavior on blur    { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }
        }

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: loginState.visible ? 0.6 : 0.4
            Behavior on opacity { NumberAnimation { duration: 400 } }
        }
    }

    // Captures composited backdrop only while the login ripple runs.
    ShaderEffectSource {
        id: backdropSource
        sourceItem: backdropLayer
        live: loginRippleEffect.visible
        hideSource: false
    }

    // Plays the aspect-corrected water-drop ripple over backdropSource.
    ShaderEffect {
        id: loginRippleEffect
        anchors.fill: parent
        property var source: backdropSource
        property real uProgress: container.loginRippleProgress
        property vector2d uOrigin: container.loginRippleOrigin
        property real uAspect: width / Math.max(height, 1)
        fragmentShader: Qt.resolvedUrl("shaders/login-ripple.frag.qsb")
        visible: container.loginRippleProgress < 1.1
    }
    NumberAnimation {
        id: loginRippleAnim
        target: container
        property: "loginRippleProgress"
        from: 0.0
        to: 1.1
        duration: 1500
        easing.type: Easing.OutCubic
    }

    PowerBar {
        anchors { top: parent.top; right: parent.right; topMargin: 30; rightMargin: 40 }
        textColor: container.extractedAccent
        iconFontFamily: container.iconFontFamily
        z: 100
        opacity: container.uiReady ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    Shortcut {
        sequence: "Escape"
        enabled: loginState.visible && !userPopup.visible && !sessionPopup.visible
        onActivated: {
            loginState.visible = false;
            loginState.isError = false;
            container.authMessage = "";
            passwordField.text = "";
            container.forceActiveFocus();
        }
    }
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: loginState.visible && !userPopup.visible && !sessionPopup.visible
        onActivated: container.doLogin()
    }

    // Kanji date header synced to _dateNow.
    Text {
        id: dateText
        text: container.kanjiDate(container._dateNow)
        color: container.extractedAccent
        font.pixelSize: 22
        font.family: container.uiFont
        anchors { top: parent.top; left: parent.left; topMargin: 50; leftMargin: 60 }
        opacity: container.uiReady ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    Item {
        id: lockState
        anchors.fill: parent
        visible: !loginState.visible
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 400 } }

        Clock {
            id: mainClock
            anchors.centerIn: parent
            baseAccent: container.extractedAccent
            fontFamily: container.uiFont
            opacity: container.uiReady ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 300 } }
        }

        Text {
            text: "何かキーを押してください"
            color: config.textColor || "#e8eeff"
            font.pixelSize: 16
            font.family: container.uiFont
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 100 }
            opacity: 0.5
        }

        MouseArea {
            anchors.fill: parent
            onClicked: { loginState.visible = true; passwordField.forceActiveFocus(); }
        }
    }

    Item {
        id: loginState
        anchors.fill: parent
        visible: false
        opacity: visible ? 1 : 0
        z: 10
        Behavior on opacity { NumberAnimation { duration: 400 } }
        onVisibleChanged: { if (visible) passwordField.forceActiveFocus(); }

        property bool isError: false

        SequentialAnimation {
            id: shakeAnimation
            loops: 2
            NumberAnimation { target: shakeOffset; property: "x"; from: 0; to: -10; duration: 50; easing.type: Easing.InOutQuad }
            NumberAnimation { target: shakeOffset; property: "x"; from: -10; to: 10; duration: 50; easing.type: Easing.InOutQuad }
            NumberAnimation { target: shakeOffset; property: "x"; from: 10; to: 0; duration: 50; easing.type: Easing.InOutQuad }
            onStopped: loginState.isError = false
        }

        Rectangle {
            id: loginCard
            width: 380
            height: 480 + (numLockIndicator.visible ? 28 : 0) + (capsLockIndicator.visible ? 28 : 0) + (authStatusText.visible ? 28 : 0)
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
            transform: Translate { id: shakeOffset; x: 0 }
            color: Qt.alpha(loginState.isError ? "#442222" : container.baseColor, 0.7)
            radius: 32
            Behavior on color  { ColorAnimation { duration: 200 } }
            Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.InOutQuad } }
            Behavior on y      { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 40
                spacing: 12

                // Circular user avatar masked on the GPU with fallback initial.
                Item {
                    Layout.preferredWidth: 120
                    Layout.preferredHeight: 120
                    Layout.alignment: Qt.AlignHCenter

                    Rectangle {
                        id: avatarFallback
                        anchors.fill: parent
                        color: container.surfaceColor
                        radius: width / 2
                        visible: avatar.status !== Image.Ready
                        Text {
                            anchors.centerIn: parent
                            text: {
                                let n = "";
                                if (typeof userModel !== "undefined" && userModel.count > 0) {
                                    const idx = Math.max(0, Math.min(container.userIndex, userModel.count - 1));
                                    const d = userModel.data(userModel.index(idx, 0), Qt.DisplayRole);
                                    const nr = userModel.data(userModel.index(idx, 0), Qt.UserRole + 1);
                                    n = d ? d.toString() : (nr ? nr.toString() : "U");
                                } else {
                                    n = sddm.lastUser ? sddm.lastUser : "U";
                                }
                                return n.charAt(0).toUpperCase();
                            }
                            color: container.extractedAccent
                            font.pixelSize: 48
                            font.family: container.uiFont
                            font.weight: Font.Bold
                        }
                    }

                    Image {
                        id: avatar
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(120, 120)
                        smooth: true
                        visible: false
                        layer.enabled: true
                        property url fallbackSource: Qt.resolvedUrl("assets/avatar.jpg")
                        property int fallbackStage: 0
                        readonly property string iconRoleSource: {
                            if (typeof userModel !== "undefined" && userModel.count > 0) {
                                const idx = Math.max(0, Math.min(container.userIndex, userModel.count - 1));
                                const mi = userModel.index(idx, 0);
                                const icon = userModel.data(mi, Qt.UserRole + 4);
                                if (icon && icon.toString().length > 0) return icon.toString();
                            }
                            return "";
                        }
                        readonly property string accountsSource: {
                            if (typeof userModel !== "undefined" && userModel.count > 0) {
                                const idx = Math.max(0, Math.min(container.userIndex, userModel.count - 1));
                                const mi = userModel.index(idx, 0);
                                const uname = userModel.data(mi, Qt.UserRole + 1);
                                if (uname) return "file:///var/lib/AccountsService/icons/" + encodeURIComponent(uname.toString());
                            }
                            return "";
                        }
                        source: {
                            if (fallbackStage === 0 && iconRoleSource) return iconRoleSource;
                            if (fallbackStage <= 1 && accountsSource) return accountsSource;
                            return fallbackSource;
                        }
                        onIconRoleSourceChanged: fallbackStage = 0
                        onAccountsSourceChanged: fallbackStage = 0
                        onStatusChanged: {
                            if (status === Image.Error && fallbackStage < 2) {
                                fallbackStage += 1;
                            }
                        }
                    }

                    Rectangle {
                        id: avatarMask
                        anchors.fill: parent
                        radius: width / 2
                        visible: false
                        layer.enabled: true
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: avatar
                        maskEnabled: true
                        maskSource: avatarMask
                        visible: avatar.status === Image.Ready
                    }
                }

                // User selector button.
                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.min(280, userNameLabel.implicitWidth + 40)
                    Layout.preferredHeight: userNameLabel.implicitHeight + 20
                    Layout.topMargin: 6
                    Rectangle {
                        anchors.fill: parent
                        color: "white"
                        opacity: userClickArea.pressed ? 0.2 : 0
                        radius: 12
                        Behavior on opacity { NumberAnimation { duration: 100 } }
                    }
                    Text {
                        id: userNameLabel
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, 260)
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: {
                            if (typeof userModel !== "undefined" && userModel.count > 0) {
                                const idx = Math.max(0, Math.min(container.userIndex, userModel.count - 1));
                                const modelIdx = userModel.index(idx, 0);
                                const display = userModel.data(modelIdx, Qt.DisplayRole);
                                const edit = userModel.data(modelIdx, Qt.EditRole);
                                const nr = userModel.data(modelIdx, Qt.UserRole + 1);
                                const realName = userModel.data(modelIdx, Qt.UserRole + 2);
                                const finalName = display ? display.toString() : (realName ? realName.toString() : (nr ? nr.toString() : (edit ? edit.toString() : "User")));
                                return container.cleanName(finalName) + (userModel.count > 1 ? " ▾" : "");
                            }
                            return container.cleanName(sddm.lastUser ? sddm.lastUser : "User");
                        }
                        color: "white"
                        font.pixelSize: 24
                        font.weight: Font.Bold
                        font.family: container.uiFont
                    }
                    MouseArea { id: userClickArea; anchors.fill: parent; onClicked: userPopup.open() }
                    scale: userClickArea.pressed ? 0.95 : 1.0
                    Behavior on scale { NumberAnimation { duration: 100 } }
                }

                // Session selector pill.
                Rectangle {
                    id: sessionPill
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 180
                    Layout.preferredHeight: 36
                    clip: true
                    color: (sessionClickArea.pressed || sessionPopup.opened) ? container.surfaceVariantColor : container.surfaceColor
                    radius: 18
                    border.width: 1
                    border.color: (sessionClickArea.pressed || sessionPopup.opened) ? container.extractedAccent : container.surfaceVariantColor
                    scale: sessionClickArea.pressed ? 0.95 : 1.0
                    Behavior on scale { NumberAnimation { duration: 100 } }

                    RowLayout {
                        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                        spacing: 8
                        Text {
                            text: "󰟀"
                            color: container.extractedAccent
                            font.pixelSize: 16
                            font.family: container.iconFontFamily
                        }
                        Text {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: {
                                if (typeof sessionModel !== "undefined" && sessionModel.count > 0) {
                                    const idx = Math.max(0, Math.min(container.sessionIndex, sessionModel.count - 1));
                                    const modelIdx = sessionModel.index(idx, 0);
                                    const n = sessionModel.data(modelIdx, Qt.UserRole + 4);
                                    const f = sessionModel.data(modelIdx, Qt.UserRole + 2);
                                    const d = sessionModel.data(modelIdx, Qt.DisplayRole);
                                    const finalName = n ? n.toString() : (f ? f.toString() : (d ? d.toString() : "Session " + (idx + 1)));
                                    return container.cleanName(finalName) + (sessionModel.count > 1 ? " ▾" : "");
                                }
                                return "Hyprland";
                            }
                            color: "white"
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            font.family: container.uiFont
                        }
                    }
                    MouseArea { id: sessionClickArea; anchors.fill: parent; onClicked: sessionPopup.open() }
                }

                // Password entry input with secure IME hints.
                TextField {
                    id: passwordField
                    Layout.topMargin: 24
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredHeight: 48
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: 18
                    font.family: container.uiFont
                    color: "white"
                    enabled: !container.isLoggingIn
                    background: Rectangle {
                        color: container.surfaceColor
                        radius: 16
                        border.width: passwordField.activeFocus ? 2 : 0
                        border.color: container.extractedAccent
                        opacity: passwordField.enabled ? 1.0 : 0.5
                    }
                    Text {
                        text: "パスワードを入力"
                        color: "gray"
                        font.pixelSize: 16
                        font.family: container.uiFont
                        visible: !passwordField.text && !passwordField.preeditText
                        anchors.centerIn: parent
                        opacity: 0.5
                    }
                    onAccepted: container.doLogin()
                }

                Text {
                    id: capsLockIndicator
                    text: "Caps Lock is on"
                    color: "#F38BA8"
                    font.pixelSize: 13
                    font.family: container.uiFont
                    font.weight: Font.Medium
                    Layout.alignment: Qt.AlignHCenter
                    visible: typeof keyboard !== "undefined" && typeof keyboard.capsLock !== "undefined" && keyboard.capsLock
                }

                Text {
                    id: numLockIndicator
                    text: "Num Lock is on"
                    color: container.extractedAccent
                    font.pixelSize: 13
                    font.family: container.uiFont
                    font.weight: Font.Medium
                    Layout.alignment: Qt.AlignHCenter
                    visible: typeof keyboard !== "undefined" && typeof keyboard.numLock !== "undefined" && keyboard.numLock
                }

                Text {
                    id: authStatusText
                    text: container.authMessage
                    color: "#F38BA8"
                    font.pixelSize: 12
                    font.family: container.uiFont
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    visible: container.authMessage !== ""
                }

                // Submit login button.
                RoundButton {
                    id: loginButton
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 64
                    Layout.preferredHeight: 64
                    focusPolicy: Qt.NoFocus
                    enabled: !container.isLoggingIn
                    contentItem: Text {
                        text: container.isLoggingIn ? "⋯" : "→"
                        color: "white"
                        font.pixelSize: 32
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        color: container.isLoggingIn ? container.surfaceVariantColor : (loginButton.pressed ? Qt.darker(container.extractedAccent, 1.1) : container.extractedAccent)
                        radius: 32
                        opacity: container.isLoggingIn ? 0.5 : 1.0
                    }
                    onClicked: container.doLogin()
                }

                Item { Layout.fillHeight: true }
            }
        }
    }

    Keys.onPressed: function(event) {
        if (!loginState.visible) {
            loginState.visible = true;
            passwordField.forceActiveFocus();
            event.accepted = true;
        }
    }

    // User selector popup.
    Popup {
        id: userPopup
        width: 260
        height: (typeof userModel !== "undefined") ? Math.min(300, userModel.count * 50 + 20) : 100
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2 - 50
        modal: true; focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onOpened: {
            userList.currentIndex = container.userIndex;
            userList.forceActiveFocus();
        }
        onClosed: if (loginState.visible) passwordField.forceActiveFocus()
        background: Rectangle { color: container.baseColor; radius: 24; opacity: 0.95; border.color: container.surfaceVariantColor; border.width: 1 }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 } }
        exit:  Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 200 } }
        ListView {
            id: userList
            anchors.fill: parent; anchors.margins: 10
            model: (typeof userModel !== "undefined") ? userModel : null
            spacing: 5; clip: true; focus: true
            delegate: ItemDelegate {
                id: userDel
                required property int index
                width: ListView.view ? ListView.view.width : 0
                height: 40
                property bool isCurrent: userDel.index === userList.currentIndex
                background: Rectangle {
                    color: userDel.isCurrent ? container.surfaceVariantColor : (userDel.hovered ? container.surfaceColor : "transparent")
                    radius: 12
                    Rectangle {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 8 }
                        width: 4; height: userDel.isCurrent ? 16 : 0
                        color: container.extractedAccent; radius: 2
                        Behavior on height { NumberAnimation { duration: 150 } }
                    }
                }
                contentItem: RowLayout {
                    anchors.fill: parent; spacing: 0
                    Item { Layout.preferredWidth: 20 }
                    Rectangle {
                        Layout.preferredWidth: 28; Layout.preferredHeight: 28; Layout.alignment: Qt.AlignVCenter
                        color: userDel.isCurrent ? container.extractedAccent : container.surfaceVariantColor; radius: 14
                        Text {
                            anchors.centerIn: parent
                            text: {
                                const mIdx = userModel.index(userDel.index, 0);
                                const d = userModel.data(mIdx, Qt.DisplayRole);
                                const nr = userModel.data(mIdx, Qt.UserRole + 1);
                                return (d ? d.toString() : (nr ? nr.toString() : "U")).charAt(0).toUpperCase();
                            }
                            color: userDel.isCurrent ? container.baseColor : "white"
                            font.pixelSize: 12; font.family: container.uiFont; font.weight: Font.Bold
                        }
                    }
                    Item { Layout.preferredWidth: 12 }
                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: {
                            const mIdx = userModel.index(userDel.index, 0);
                            const d = userModel.data(mIdx, Qt.DisplayRole);
                            const nr = userModel.data(mIdx, Qt.UserRole + 1);
                            const r = userModel.data(mIdx, Qt.UserRole + 2);
                            const e = userModel.data(mIdx, Qt.EditRole);
                            return container.cleanName(d ? d : (r ? r : (nr ? nr : e)));
                        }
                        color: userDel.isCurrent ? "white" : (userDel.hovered ? "#DDDDDD" : "#AAAAAA")
                        font.pixelSize: 15; font.family: container.uiFont
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        rightPadding: 60; elide: Text.ElideRight
                    }
                }
                onClicked: { container.userIndex = userDel.index; userPopup.close(); }
            }
            Keys.onDownPressed: (event) => { event.accepted = true; userList.incrementCurrentIndex(); }
            Keys.onUpPressed: (event) => { event.accepted = true; userList.decrementCurrentIndex(); }
            Keys.onReturnPressed: (event) => { event.accepted = true; container.userIndex = userList.currentIndex; userPopup.close(); }
            Keys.onEnterPressed: (event) => { event.accepted = true; container.userIndex = userList.currentIndex; userPopup.close(); }
        }
    }

    // Session selector popup.
    Popup {
        id: sessionPopup
        width: 260
        height: (typeof sessionModel !== "undefined") ? Math.min(250, sessionModel.count * 50 + 20) : 100
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2 + 80
        modal: true; focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onOpened: {
            sessionList.currentIndex = container.sessionIndex;
            sessionList.forceActiveFocus();
        }
        onClosed: if (loginState.visible) passwordField.forceActiveFocus()
        background: Rectangle { color: container.baseColor; radius: 24; opacity: 0.95; border.color: container.surfaceVariantColor; border.width: 1 }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 } }
        exit:  Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 200 } }
        ListView {
            id: sessionList
            anchors.fill: parent; anchors.margins: 10
            model: (typeof sessionModel !== "undefined") ? sessionModel : null
            spacing: 5; clip: true; focus: true
            delegate: ItemDelegate {
                id: sessDel
                required property int index
                width: ListView.view ? ListView.view.width : 0
                height: 40
                property bool isCurrent: sessDel.index === sessionList.currentIndex
                background: Rectangle {
                    color: sessDel.isCurrent ? container.surfaceVariantColor : (sessDel.hovered ? container.surfaceColor : "transparent")
                    radius: 12
                    Rectangle {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 8 }
                        width: 4; height: sessDel.isCurrent ? 16 : 0
                        color: container.extractedAccent; radius: 2
                        Behavior on height { NumberAnimation { duration: 150 } }
                    }
                }
                contentItem: RowLayout {
                    anchors.fill: parent; spacing: 0
                    Item { Layout.preferredWidth: 20 }
                    Text {
                        Layout.preferredWidth: 40
                        text: "󰟀"
                        color: sessDel.isCurrent ? container.extractedAccent : "gray"
                        font.pixelSize: 16
                        font.family: container.iconFontFamily
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: {
                            const nv = sessionModel.data(sessionModel.index(sessDel.index, 0), Qt.UserRole + 4);
                            const fv = sessionModel.data(sessionModel.index(sessDel.index, 0), Qt.UserRole + 2);
                            return container.cleanName(nv ? nv : fv);
                        }
                        color: sessDel.isCurrent ? "white" : "#AAAAAA"
                        font.pixelSize: 14; font.family: container.uiFont
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        rightPadding: 60; elide: Text.ElideRight
                    }
                }
                onClicked: { container.sessionIndex = sessDel.index; sessionPopup.close(); }
            }
            Keys.onDownPressed: (event) => { event.accepted = true; sessionList.incrementCurrentIndex(); }
            Keys.onUpPressed: (event) => { event.accepted = true; sessionList.decrementCurrentIndex(); }
            Keys.onReturnPressed: (event) => { event.accepted = true; container.sessionIndex = sessionList.currentIndex; sessionPopup.close(); }
            Keys.onEnterPressed: (event) => { event.accepted = true; container.sessionIndex = sessionList.currentIndex; sessionPopup.close(); }
        }
    }
}
