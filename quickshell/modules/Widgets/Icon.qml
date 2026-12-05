import QtQuick

// Shared Material Symbols icon wrapper — kuru's MatIcon.qml pattern.
// Centralizes font.family in one place (never repeated per call site) and
// takes icons by readable NAME (e.g. "bluetooth") instead of a hand-typed
// Unicode private-use glyph — eliminates both recurring bug classes this
// session hit repeatedly: missing font.family (tofu boxes) and glyph
// corruption from retyping private-use codepoints.
Text {
    id: iconRoot

    required property string icon
    property real fill: root.vibe ? root.vibe.iconFill : 0

    font.family: "Material Symbols Rounded"
    font.hintingPreference: Font.PreferFullHinting
    renderType: Text.NativeRendering
    text: iconRoot.icon

    // opsz fixed rather than derived from font.pixelSize: writing any
    // sub-property of the "font" grouped value (like variableAxes here)
    // fires a change signal for the whole group, so reading font.pixelSize
    // back into variableAxes creates a self-triggering loop. Material
    // Symbols looks fine across our icon sizes at a flat optical size.
    font.variableAxes: {
        "FILL": iconRoot.fill,
        "opsz": 24,
        "GRAD": root.vibe ? root.vibe.iconGrade : 0,
        "wght": root.vibe ? root.vibe.iconWeight : 400
    }
}
