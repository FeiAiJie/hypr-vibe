import QtQuick
import QtQuick.Layouts
import "base"

// Desktop calculator widget with basic, programmer, and unit conversion modes.
WidgetBase {
    id: widgetRoot

    widgetId: "calculator"
    showBorder: true
    acceptsKeyboardInput: true
    interactive: true

    readonly property int contentMargin: widgetRoot.s(16)
    readonly property int cardWidth: widgetRoot.s(220)
    implicitWidth: contentCol.implicitWidth + contentMargin * 2
    implicitHeight: contentCol.implicitHeight + contentMargin * 2

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    readonly property color labelColor: root.vibe ? root.vibe.text : "#F5F3F7"
    readonly property color mutedColor: root.vibe ? root.vibe.textMuted : "#9E9DB3"
    readonly property color accentColor: root.vibe ? root.vibe.accent : "#8EA6FF"
    readonly property string labelFont: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"

    // Active calculator tab ("basic", "programmer", or "units").
    property string mode: "basic"

    // Basic arithmetic state and recursive-descent expression evaluator.
    property string basicExpr: ""
    property string basicResult: ""

    function evalBasic(src) {
        let pos = 0;
        function skipWs() { while (pos < src.length && /\s/.test(src[pos])) pos++; }
        function peek() { skipWs(); return src[pos]; }
        function err() { throw "bad expr"; }
        function parseNumber() {
            skipWs();
            const start = pos;
            let dots = 0;
            while (pos < src.length && /[0-9.]/.test(src[pos])) {
                if (src[pos] === ".") {
                    dots++;
                    if (dots > 1) err();
                }
                pos++;
            }
            const tok = src.slice(start, pos);
            if (!tok || tok === ".") err();
            const v = parseFloat(tok);
            if (!Number.isFinite(v)) err();
            return v;
        }
        function parseUnary() {
            if (peek() === "-") { pos++; return -parseUnary(); }
            if (peek() === "+") { pos++; return parseUnary(); }
            if (peek() === "(") {
                pos++;
                const v = parseExpr();
                if (peek() !== ")") err();
                pos++;
                return v;
            }
            return parseNumber();
        }
        function parseTerm() {
            let v = parseUnary();
            while (peek() === "*" || peek() === "/") {
                const op = peek(); pos++;
                const rhs = parseUnary();
                v = (op === "*") ? v * rhs : v / rhs;
            }
            return v;
        }
        function parseExpr() {
            let v = parseTerm();
            while (peek() === "+" || peek() === "-") {
                const op = peek(); pos++;
                const rhs = parseTerm();
                v = (op === "+") ? v + rhs : v - rhs;
            }
            return v;
        }
        const result = parseExpr();
        skipWs();
        if (pos !== src.length || !Number.isFinite(result)) err();
        return result;
    }

    // Handles keypad input for basic arithmetic mode.
    function basicPress(key) {
        if (key === "C") { widgetRoot.basicExpr = ""; widgetRoot.basicResult = ""; return; }
        if (key === "BS") { widgetRoot.basicExpr = widgetRoot.basicExpr.slice(0, -1); return; }
        if (key === "=") {
            try {
                const v = widgetRoot.evalBasic(widgetRoot.basicExpr.replace(/×/g, "*").replace(/÷/g, "/"));
                widgetRoot.basicResult = Number.isFinite(v) ? String(v) : "Error";
            } catch (e) {
                widgetRoot.basicResult = "Error";
            }
            return;
        }
        widgetRoot.basicExpr += key;
    }

    // Programmer mode state (unsigned 8/16/32-bit integer arithmetic).
    property int bitWidth: 32
    readonly property var bitWidthOptions: [8, 16, 32]
    property real progValue: 0
    property string pendingOp: ""
    property var pendingOperand: null
    property string progBase: "dec"
    property string progEntry: ""

    // Returns the unsigned bitmask for the active bit width.
    function widthMask() {
        return widgetRoot.bitWidth === 32 ? 0xFFFFFFFF : ((1 << widgetRoot.bitWidth) - 1);
    }

    // Clamps a number to an unsigned integer of the active bit width.
    function maskToWidth(v) {
        return ((v >>> 0) & widgetRoot.widthMask()) >>> 0;
    }

    // Returns valid digit characters for the given base.
    function progDigitsFor(base) {
        if (base === "hex") return "0123456789ABCDEF";
        if (base === "dec") return "0123456789";
        if (base === "oct") return "01234567";
        return "01";
    }

    // Maps base names to numeric radices.
    function progRadix(base) {
        return base === "hex" ? 16 : base === "oct" ? 8 : base === "bin" ? 2 : 10;
    }

    // Formats the current unsigned programmer value in the requested base.
    function progDisplay(base) {
        return widgetRoot.maskToWidth(widgetRoot.progValue).toString(widgetRoot.progRadix(base)).toUpperCase();
    }

    // Parses the raw entry buffer into progValue.
    function progCommitEntry() {
        if (widgetRoot.progEntry === "") return;
        const v = parseInt(widgetRoot.progEntry, widgetRoot.progRadix(widgetRoot.progBase));
        if (!isNaN(v)) widgetRoot.progValue = widgetRoot.maskToWidth(v);
    }

    // Appends a digit valid for the active base.
    function progDigitPress(ch) {
        if (widgetRoot.progDigitsFor(widgetRoot.progBase).indexOf(ch) < 0) return;
        widgetRoot.progEntry += ch;
        widgetRoot.progCommitEntry();
    }

    // Switches active input base after committing buffered digits.
    function progSelectBase(base) {
        widgetRoot.progCommitEntry();
        widgetRoot.progBase = base;
        widgetRoot.progEntry = "";
    }

    // Queues a binary bitwise operator and saves the left operand.
    function progOpPress(op) {
        widgetRoot.progCommitEntry();
        widgetRoot.pendingOp = op;
        widgetRoot.pendingOperand = widgetRoot.maskToWidth(widgetRoot.progValue);
        widgetRoot.progEntry = "";
        widgetRoot.progValue = 0;
    }

    // Evaluates the pending bitwise or shift operation within bitWidth.
    function progEquals() {
        widgetRoot.progCommitEntry();
        if (widgetRoot.pendingOp === "" || widgetRoot.pendingOperand === null) return;
        const a = widgetRoot.pendingOperand, b = widgetRoot.maskToWidth(widgetRoot.progValue);
        let r = 0;
        if (widgetRoot.pendingOp === "AND") r = a & b;
        else if (widgetRoot.pendingOp === "OR") r = a | b;
        else if (widgetRoot.pendingOp === "XOR") r = a ^ b;
        else if (widgetRoot.pendingOp === "<<") r = b >= widgetRoot.bitWidth ? 0 : (a << b);
        else if (widgetRoot.pendingOp === ">>") r = b >= widgetRoot.bitWidth ? 0 : (a >>> b);
        widgetRoot.progValue = widgetRoot.maskToWidth(r);
        widgetRoot.pendingOp = "";
        widgetRoot.pendingOperand = null;
        widgetRoot.progEntry = "";
    }

    // Inverts all bits of progValue within the active bit width.
    function progNot() {
        widgetRoot.progCommitEntry();
        widgetRoot.progValue = widgetRoot.maskToWidth(~widgetRoot.progValue);
        widgetRoot.progEntry = "";
    }

    // Resets programmer mode value and pending operation.
    function progClear() {
        widgetRoot.progValue = 0;
        widgetRoot.pendingOp = "";
        widgetRoot.pendingOperand = null;
        widgetRoot.progEntry = "";
    }

    // Unit conversion tables and state for data size and time.
    readonly property var unitCategories: ["Data", "Time"]
    property string unitCategory: "Data"
    readonly property var dataUnits: ["B", "KB", "MB", "GB", "KiB", "MiB", "GiB"]
    readonly property var dataFactors: ({ "B": 1, "KB": 1e3, "MB": 1e6, "GB": 1e9, "KiB": 1024, "MiB": 1024*1024, "GiB": 1024*1024*1024 })
    readonly property var timeUnits: ["ms", "s", "min", "hr"]
    readonly property var timeFactors: ({ "ms": 0.001, "s": 1, "min": 60, "hr": 3600 })

    property string fromUnit: "MB"
    property string toUnit: "MiB"
    property string fromValueText: "1"

    function unitsFor(cat) { return cat === "Data" ? widgetRoot.dataUnits : widgetRoot.timeUnits; }
    function factorsFor(cat) { return cat === "Data" ? widgetRoot.dataFactors : widgetRoot.timeFactors; }

    // Cycles the source or destination unit within the active category.
    function cycleUnit(which) {
        const units = widgetRoot.unitsFor(widgetRoot.unitCategory);
        const cur = which === "from" ? widgetRoot.fromUnit : widgetRoot.toUnit;
        const idx = units.indexOf(cur);
        const next = units[(idx + 1) % units.length];
        if (which === "from") widgetRoot.fromUnit = next; else widgetRoot.toUnit = next;
    }

    readonly property real unitResult: {
        const factors = widgetRoot.factorsFor(widgetRoot.unitCategory);
        const v = parseFloat(widgetRoot.fromValueText);
        if (isNaN(v)) return NaN;
        const base = v * (factors[widgetRoot.fromUnit] || 1);
        return base / (factors[widgetRoot.toUnit] || 1);
    }

    // Formats unit conversion output adaptively for small and large values.
    function formatUnitResult(v) {
        if (!Number.isFinite(v)) return "--";
        if (v !== 0 && (Math.abs(v) < 0.0001 || Math.abs(v) >= 1e9)) {
            return v.toExponential(4);
        }
        return Number(v.toFixed(6)).toString();
    }

    onUnitCategoryChanged: {
        const units = widgetRoot.unitsFor(widgetRoot.unitCategory);
        widgetRoot.fromUnit = units[0];
        widgetRoot.toUnit = units[1] || units[0];
    }

    // Reusable keypad button with hover and disabled styling.
    component CalcButton: Rectangle {
        id: btn
        property string label: ""
        property bool buttonEnabled: true
        property bool accent: false
        signal pressedTap()
        implicitWidth: widgetRoot.s(38)
        implicitHeight: widgetRoot.s(28)
        radius: root.sharpCorners ? 0 : widgetRoot.s(6)
        opacity: buttonEnabled ? 1.0 : 0.5
        color: hov.hovered && buttonEnabled
            ? (accent ? Qt.rgba(widgetRoot.accentColor.r, widgetRoot.accentColor.g, widgetRoot.accentColor.b, 0.35) : Qt.rgba(1, 1, 1, 0.16))
            : (accent ? Qt.rgba(widgetRoot.accentColor.r, widgetRoot.accentColor.g, widgetRoot.accentColor.b, 0.22) : Qt.rgba(1, 1, 1, 0.09))
        Text {
            anchors.centerIn: parent
            text: btn.label
            font.pixelSize: widgetRoot.s(12)
            font.bold: true
            font.family: widgetRoot.labelFont
            color: btn.accent ? widgetRoot.accentColor : widgetRoot.labelColor
        }
        HoverHandler { id: hov; enabled: btn.buttonEnabled; cursorShape: Qt.PointingHandCursor }
        TapHandler { enabled: btn.buttonEnabled; onTapped: btn.pressedTap() }
    }

    Column {
        id: contentCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: widgetRoot.contentMargin
        spacing: widgetRoot.s(10)

        // Mode switcher tabs.
        RowLayout {
            width: widgetRoot.cardWidth
            spacing: widgetRoot.s(6)
            Repeater {
                model: ["basic", "programmer", "units"]
                delegate: Rectangle {
                    id: modeBtn
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: widgetRoot.s(22)
                    radius: root.sharpCorners ? 0 : widgetRoot.s(6)
                    readonly property bool active: widgetRoot.mode === modeBtn.modelData
                    color: modeBtn.active ? Qt.rgba(widgetRoot.accentColor.r, widgetRoot.accentColor.g, widgetRoot.accentColor.b, 0.30) : Qt.rgba(1, 1, 1, 0.06)
                    Text {
                        anchors.centerIn: parent
                        text: modeBtn.modelData === "basic" ? "Basic" : modeBtn.modelData === "programmer" ? "Prog" : "Units"
                        font.pixelSize: widgetRoot.s(10)
                        font.family: widgetRoot.labelFont
                        color: modeBtn.active ? widgetRoot.accentColor : widgetRoot.mutedColor
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: widgetRoot.mode = modeBtn.modelData }
                }
            }
        }

        // Basic calculator display and keypad.
        Column {
            visible: widgetRoot.mode === "basic"
            width: widgetRoot.cardWidth
            spacing: widgetRoot.s(6)

            Rectangle {
                width: parent.width
                height: widgetRoot.s(40)
                radius: root.sharpCorners ? 0 : widgetRoot.s(6)
                color: Qt.rgba(1, 1, 1, 0.06)
                Column {
                    anchors.fill: parent
                    anchors.margins: widgetRoot.s(6)
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignRight
                        text: widgetRoot.basicExpr.length ? widgetRoot.basicExpr : "0"
                        elide: Text.ElideLeft
                        font.pixelSize: widgetRoot.s(11)
                        font.family: widgetRoot.labelFont
                        color: widgetRoot.mutedColor
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignRight
                        text: widgetRoot.basicResult
                        font.pixelSize: widgetRoot.s(15)
                        font.bold: true
                        font.family: widgetRoot.labelFont
                        color: widgetRoot.labelColor
                    }
                }
            }

            GridLayout {
                width: widgetRoot.cardWidth
                columns: 4
                columnSpacing: widgetRoot.s(4)
                rowSpacing: widgetRoot.s(4)
                Repeater {
                    model: ["7","8","9","÷","4","5","6","×","1","2","3","-","C","0",".","+"]
                    delegate: CalcButton {
                        required property string modelData
                        label: modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: widgetRoot.s(28)
                        onPressedTap: widgetRoot.basicPress(modelData)
                    }
                }
                CalcButton {
                    label: "="
                    accent: true
                    Layout.columnSpan: 4
                    Layout.fillWidth: true
                    Layout.preferredHeight: widgetRoot.s(28)
                    onPressedTap: widgetRoot.basicPress("=")
                }
            }
        }

        // Programmer calculator width selector, base rows, and bitwise keypad.
        Column {
            visible: widgetRoot.mode === "programmer"
            width: widgetRoot.cardWidth
            spacing: widgetRoot.s(6)

            RowLayout {
                width: parent.width
                Text {
                    Layout.fillWidth: true
                    text: "Width"
                    font.pixelSize: widgetRoot.s(11)
                    font.bold: true
                    font.family: widgetRoot.labelFont
                    color: widgetRoot.mutedColor
                }
                Repeater {
                    model: widgetRoot.bitWidthOptions
                    delegate: CalcButton {
                        required property int modelData
                        label: String(modelData)
                        implicitWidth: widgetRoot.s(30)
                        implicitHeight: widgetRoot.s(20)
                        accent: widgetRoot.bitWidth === modelData
                        onPressedTap: { widgetRoot.progClear(); widgetRoot.bitWidth = modelData; }
                    }
                }
            }

            Repeater {
                model: ["hex", "dec", "oct", "bin"]
                delegate: Rectangle {
                    id: baseRow
                    required property string modelData
                    width: widgetRoot.cardWidth
                    height: widgetRoot.s(22)
                    radius: root.sharpCorners ? 0 : widgetRoot.s(5)
                    readonly property bool active: widgetRoot.progBase === baseRow.modelData
                    color: baseRow.active ? Qt.rgba(widgetRoot.accentColor.r, widgetRoot.accentColor.g, widgetRoot.accentColor.b, 0.18) : "transparent"
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: widgetRoot.s(2)
                        Text {
                            Layout.preferredWidth: widgetRoot.s(30)
                            text: baseRow.modelData.toUpperCase()
                            font.pixelSize: widgetRoot.s(11)
                            font.bold: true
                            font.family: widgetRoot.labelFont
                            color: baseRow.active ? widgetRoot.accentColor : widgetRoot.mutedColor
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            text: widgetRoot.progDisplay(baseRow.modelData)
                            elide: Text.ElideLeft
                            font.pixelSize: widgetRoot.s(12)
                            font.bold: true
                            font.family: widgetRoot.labelFont
                            color: widgetRoot.labelColor
                        }
                    }
                    TapHandler { onTapped: widgetRoot.progSelectBase(baseRow.modelData) }
                }
            }

            GridLayout {
                width: widgetRoot.cardWidth
                columns: 4
                columnSpacing: widgetRoot.s(4)
                rowSpacing: widgetRoot.s(4)
                Repeater {
                    model: ["1","2","3","4","5","6","7","8","9","A","B","C","D","E","F","0"]
                    delegate: CalcButton {
                        required property string modelData
                        label: modelData
                        buttonEnabled: widgetRoot.progDigitsFor(widgetRoot.progBase).indexOf(modelData) >= 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: widgetRoot.s(26)
                        onPressedTap: widgetRoot.progDigitPress(modelData)
                    }
                }
            }

            GridLayout {
                width: widgetRoot.cardWidth
                columns: 4
                columnSpacing: widgetRoot.s(4)
                rowSpacing: widgetRoot.s(4)
                Repeater {
                    model: ["AND","OR","XOR","NOT","<<",">>","=","CLR"]
                    delegate: CalcButton {
                        required property string modelData
                        label: modelData
                        accent: modelData === "="
                        Layout.fillWidth: true
                        Layout.preferredHeight: widgetRoot.s(26)
                        onPressedTap: {
                            if (modelData === "NOT") widgetRoot.progNot();
                            else if (modelData === "=") widgetRoot.progEquals();
                            else if (modelData === "CLR") widgetRoot.progClear();
                            else widgetRoot.progOpPress(modelData);
                        }
                    }
                }
            }
        }

        // Unit conversion controls and output display.
        Column {
            visible: widgetRoot.mode === "units"
            width: widgetRoot.cardWidth
            spacing: widgetRoot.s(8)

            RowLayout {
                width: parent.width
                spacing: widgetRoot.s(4)
                Repeater {
                    model: widgetRoot.unitCategories
                    delegate: CalcButton {
                        required property string modelData
                        label: modelData
                        Layout.fillWidth: true
                        accent: widgetRoot.unitCategory === modelData
                        onPressedTap: widgetRoot.unitCategory = modelData
                    }
                }
            }

            RowLayout {
                width: parent.width
                spacing: widgetRoot.s(6)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: widgetRoot.s(28)
                    radius: root.sharpCorners ? 0 : widgetRoot.s(6)
                    color: Qt.rgba(1, 1, 1, 0.06)
                    border.width: fromInput.activeFocus ? 1 : 0
                    border.color: widgetRoot.accentColor
                    TextInput {
                        id: fromInput
                        anchors.fill: parent
                        anchors.leftMargin: widgetRoot.s(8)
                        anchors.rightMargin: widgetRoot.s(8)
                        verticalAlignment: TextInput.AlignVCenter
                        text: widgetRoot.fromValueText
                        onTextChanged: widgetRoot.fromValueText = text
                        font.pixelSize: widgetRoot.s(13)
                        font.family: widgetRoot.labelFont
                        color: widgetRoot.labelColor
                        selectByMouse: true
                        selectionColor: widgetRoot.accentColor
                        cursorVisible: activeFocus
                        activeFocusOnTab: true
                        validator: RegularExpressionValidator { regularExpression: /[0-9]*\.?[0-9]*/ }
                    }
                }
                CalcButton {
                    label: widgetRoot.fromUnit
                    implicitWidth: widgetRoot.s(52)
                    onPressedTap: widgetRoot.cycleUnit("from")
                }
            }

            RowLayout {
                width: parent.width
                spacing: widgetRoot.s(6)
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    text: widgetRoot.formatUnitResult(widgetRoot.unitResult)
                    font.pixelSize: widgetRoot.s(14)
                    font.bold: true
                    font.family: widgetRoot.labelFont
                    color: widgetRoot.accentColor
                    elide: Text.ElideLeft
                }
                CalcButton {
                    label: widgetRoot.toUnit
                    implicitWidth: widgetRoot.s(52)
                    onPressedTap: widgetRoot.cycleUnit("to")
                }
            }
        }
    }
}
