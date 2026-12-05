import QtQuick
import Quickshell
import Quickshell.Io

// Shared user profile settings (nickname & avatar path) persisted to ~/.cache/user_profile.json.
Scope {
    id: profileState

    readonly property string configPath: Quickshell.env("HOME") + "/.cache/user_profile.json"
    readonly property string defaultAvatarPath: Quickshell.env("HOME") + "/.config/quickshell/avatar.png"
    readonly property string username: Quickshell.env("USER") || "user"

    property string nickname: ""
    property string avatarPath: defaultAvatarPath
    property int    avatarRevision: 0

    readonly property string displayName: nickname.trim() !== "" ? nickname.trim() : username
    readonly property string effectiveAvatarPath: avatarPath.trim() !== "" ? avatarPath.trim() : defaultAvatarPath
    readonly property string avatarUrl: effectiveAvatarPath !== ""
        ? ("file://" + encodeURI(effectiveAvatarPath).replace(/#/g, "%23").replace(/\?/g, "%3F") + "?v=" + avatarRevision)
        : ""

    property string _lastWrittenJson: ""

    function saveProfile(newNickname, newAvatarPath) {
        const cleanNick = String(newNickname || "").replace(/[\r\n]/g, "").trim();
        const cleanAvatar = String(newAvatarPath || "").replace(/[\r\n]/g, "").trim() || profileState.defaultAvatarPath;

        profileState.nickname = cleanNick;
        profileState.avatarPath = cleanAvatar;
        profileState.avatarRevision += 1;

        const payload = {
            nickname: profileState.nickname,
            avatarPath: profileState.avatarPath
        };
        const json = JSON.stringify(payload, null, 4) + "\n";
        profileState._lastWrittenJson = json.trim();
        profileFile.setText(json);
    }

    FileView {
        id: profileFile
        path: profileState.configPath
        watchChanges: true
        atomicWrites: true
        preload: true
        blockLoading: false
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const raw = (profileFile.text() || "").trim();
            if (!raw || raw === profileState._lastWrittenJson) return;
            try {
                const p = JSON.parse(raw);
                if (typeof p.nickname === "string") profileState.nickname = p.nickname;
                if (typeof p.avatarPath === "string" && p.avatarPath.trim() !== "") {
                    profileState.avatarPath = p.avatarPath.trim();
                }
                profileState.avatarRevision += 1;
            } catch (e) {}
        }
    }
}
