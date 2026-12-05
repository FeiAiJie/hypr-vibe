import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "base"

// Mandarin and Japanese JSON flashcard deck viewer with flip and shuffle.
WidgetBase {
    id: widgetRoot

    widgetId: "flashcard"
    showBorder: true
    interactive: true

    readonly property int contentMargin: widgetRoot.s(16)
    readonly property int cardWidth: widgetRoot.s(200)
    implicitWidth: contentCol.implicitWidth + contentMargin * 2
    implicitHeight: contentCol.implicitHeight + contentMargin * 2

    surfaceColor: root.vibe ? root.vibe.surfaceOsd : Qt.rgba(0.1, 0.1, 0.15, 0.72)

    readonly property color labelColor: root.vibe ? root.vibe.text : "#F5F3F7"
    readonly property color mutedColor: root.vibe ? root.vibe.textMuted : "#9E9DB3"
    readonly property color accentColor: root.vibe ? root.vibe.accent : "#8EA6FF"
    readonly property string labelFont: root.vibe ? root.vibe.fontFamily : "MesloLGS Nerd Font Mono"

    property string language: "mandarin"
    property var deck: []
    property int cardIndex: 0
    property bool flipped: false

    readonly property var currentCard: (widgetRoot.deck.length > 0 && widgetRoot.cardIndex < widgetRoot.deck.length)
        ? widgetRoot.deck[widgetRoot.cardIndex] : null

    // Resolves the JSON deck path for the selected language.
    function deckPath(lang) {
        return Quickshell.env("HOME") + "/.config/quickshell/flashcards-" + lang + ".json";
    }

    // Returns a Fisher-Yates shuffled copy of an array.
    function shuffle(arr) {
        const a = arr.slice();
        for (let i = a.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1));
            const tmp = a[i]; a[i] = a[j]; a[j] = tmp;
        }
        return a;
    }

    // Switches active deck language and triggers a reload.
    function loadDeck(lang) {
        widgetRoot.language = lang;
        widgetRoot.flipped = false;
        widgetRoot.cardIndex = 0;
        deckFile.reload();
    }

    // Advances to the next card and resets flip state.
    function nextCard() {
        widgetRoot.flipped = false;
        if (widgetRoot.deck.length === 0) return;
        widgetRoot.cardIndex = (widgetRoot.cardIndex + 1) % widgetRoot.deck.length;
    }

    // Parses JSON deck text and filters malformed entries before shuffling.
    function _applyDeckText(rawText) {
        try {
            const parsed = JSON.parse(rawText || "");
            const valid = Array.isArray(parsed)
                ? parsed.filter(c => c && typeof c === "object" && c.word)
                : [];
            widgetRoot.deck = widgetRoot.shuffle(valid);
        } catch (e) {
            widgetRoot.deck = [];
        }
    }

    // Watches the active language flashcard deck JSON file.
    FileView {
        id: deckFile
        path: widgetRoot.deckPath(widgetRoot.language)
        watchChanges: true
        preload: true
        blockLoading: false
        onFileChanged: reload()
        onLoaded: widgetRoot._applyDeckText(deckFile.text())
        onLoadFailed: widgetRoot.deck = []
    }

    Column {
        id: contentCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: widgetRoot.contentMargin
        spacing: widgetRoot.s(10)

        RowLayout {
            width: widgetRoot.cardWidth
            spacing: widgetRoot.s(6)
            Repeater {
                model: [{ id: "mandarin", label: "Mandarin" }, { id: "japanese", label: "Japanese" }]
                delegate: Rectangle {
                    id: langBtn
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: widgetRoot.s(22)
                    radius: root.sharpCorners ? 0 : widgetRoot.s(6)
                    readonly property bool active: widgetRoot.language === langBtn.modelData.id
                    color: langBtn.active ? Qt.rgba(widgetRoot.accentColor.r, widgetRoot.accentColor.g, widgetRoot.accentColor.b, 0.30) : Qt.rgba(1, 1, 1, 0.06)
                    Text {
                        anchors.centerIn: parent
                        text: langBtn.modelData.label
                        font.pixelSize: widgetRoot.s(10)
                        font.family: widgetRoot.labelFont
                        color: langBtn.active ? widgetRoot.accentColor : widgetRoot.mutedColor
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: widgetRoot.loadDeck(langBtn.modelData.id) }
                }
            }
        }

        Rectangle {
            id: card
            width: widgetRoot.cardWidth
            height: widgetRoot.s(90)
            radius: root.sharpCorners ? 0 : widgetRoot.s(8)
            clip: true
            color: Qt.rgba(1, 1, 1, 0.06)

            Text {
                anchors.centerIn: parent
                width: parent.width - widgetRoot.s(16)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: widgetRoot.currentCard !== null
                text: widgetRoot.currentCard === null ? "" : (widgetRoot.flipped
                    ? ((widgetRoot.currentCard.reading || "") + "\n" + (widgetRoot.currentCard.meaning || ""))
                    : String(widgetRoot.currentCard.word || ""))
                font.pixelSize: widgetRoot.flipped ? widgetRoot.s(13) : widgetRoot.s(20)
                font.bold: true
                font.family: widgetRoot.labelFont
                color: widgetRoot.flipped ? widgetRoot.accentColor : widgetRoot.labelColor
            }
            Text {
                anchors.centerIn: parent
                visible: widgetRoot.currentCard === null
                text: "No cards -- edit flashcards-" + widgetRoot.language + ".json"
                width: parent.width - widgetRoot.s(16)
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: widgetRoot.s(10)
                font.family: widgetRoot.labelFont
                color: widgetRoot.mutedColor
            }
            HoverHandler { enabled: widgetRoot.currentCard !== null; cursorShape: Qt.PointingHandCursor }
            TapHandler { enabled: widgetRoot.currentCard !== null; onTapped: widgetRoot.flipped = !widgetRoot.flipped }
        }

        RowLayout {
            width: widgetRoot.cardWidth
            Text {
                Layout.fillWidth: true
                text: widgetRoot.deck.length > 0 ? ((widgetRoot.cardIndex + 1) + " / " + widgetRoot.deck.length) : ""
                font.pixelSize: widgetRoot.s(10)
                font.family: widgetRoot.labelFont
                color: widgetRoot.mutedColor
            }
            Rectangle {
                Layout.preferredWidth: widgetRoot.s(60)
                Layout.preferredHeight: widgetRoot.s(22)
                radius: root.sharpCorners ? 0 : widgetRoot.s(6)
                color: nextHov.hovered ? Qt.rgba(widgetRoot.accentColor.r, widgetRoot.accentColor.g, widgetRoot.accentColor.b, 0.35) : Qt.rgba(widgetRoot.accentColor.r, widgetRoot.accentColor.g, widgetRoot.accentColor.b, 0.20)
                Text { anchors.centerIn: parent; text: "Next"; font.pixelSize: widgetRoot.s(11); font.bold: true; color: widgetRoot.accentColor; font.family: widgetRoot.labelFont }
                HoverHandler { id: nextHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: widgetRoot.nextCard() }
            }
        }
    }
}
