import QtQuick
import QtQuick.Layouts

// Setup Assistant: developer tools, coding agents, local AI and API keys. All optional; installed in
// the background after setup (osprey-install-apps). Keys go to the login keyring at the first login.
Flickable {
    id: page
    readonly property string title: I18n.tr("Set Up for Development")
    readonly property string subtitle: I18n.tr("Optional. Everything installs in the background after setup.")
    // An email that setup-helper would refuse holds Continue here, not at the end.
    readonly property bool ready: /^([^\s@]+@[^\s@]+)?$/.test(SetupState.gitEmail.trim())

    // The Git name starts as the account's full name (typed a few pages back).
    function enter() { if (gitName.text === "") gitName.text = SetupState.fullName }

    contentHeight: col.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    readonly property var agents: [
        ["claude-code", "claude", "Claude Code", "Anthropic's coding agent"],
        ["codex", "codex", "Codex", "OpenAI's coding agent"],
        ["gemini-cli", "gemini", "Gemini CLI", "Google's coding agent"],
        ["opencode", "opencode", "OpenCode", "Open-source agent for any model"],
    ]

    ColumnLayout {
        id: col
        width: page.width
        spacing: 6

        Choice {
            Layout.fillWidth: true
            icon: "applications-development"
            title: I18n.tr("Developer Tools")
            detail: I18n.tr("Docker, mise (Node, Ruby, Go…), uv (Python), build tools, lazydocker")
            selected: SetupState.dev
            note: selected ? "✓ Selected" : ""
            onClicked: SetupState.dev = !SetupState.dev
        }

        Text {
            Layout.topMargin: 8
            text: I18n.tr("Coding agents (run with a in a terminal, or ⌘⌃A)")
            color: Style.dim
            font { family: Style.font; pixelSize: 12; weight: Font.DemiBold }
        }
        Repeater {
            model: page.agents
            delegate: Choice {
                required property var modelData
                Layout.fillWidth: true
                icon: "utilities-terminal"
                title: modelData[2]
                detail: modelData[3]
                selected: SetupState.apps.includes(modelData[0])
                note: selected ? (SetupState.agent === modelData[1] ? "✓ Default" : "✓") : ""
                onClicked: SetupState.toggleAgent(modelData[0], modelData[1])
            }
        }

        Text {
            Layout.topMargin: 8
            text: I18n.tr("On this computer")
            color: Style.dim
            font { family: Style.font; pixelSize: 12; weight: Font.DemiBold }
        }
        Choice {
            Layout.fillWidth: true
            icon: "starred"
            title: I18n.tr("Local AI")
            detail: I18n.tr("Ollama with Gemma 3 (about 4 GB). Search can answer without the internet.")
            selected: SetupState.apps.includes("ollama")
            note: selected ? "✓ Selected" : ""
            onClicked: SetupState.toggleApp("ollama")
        }
        Choice {
            Layout.fillWidth: true
            icon: "audio-input-microphone"
            title: I18n.tr("Dictation")
            detail: I18n.tr("Press ⌘⌃D and speak; Whisper types it for you, privately (about 300 MB).")
            selected: SetupState.apps.includes("dictation")
            note: selected ? "✓ Selected" : ""
            onClicked: SetupState.toggleApp("dictation")
        }

        Text {
            Layout.topMargin: 8
            text: I18n.tr("Git (change it later in System Settings › Developer)")
            color: Style.dim
            font { family: Style.font; pixelSize: 12; weight: Font.DemiBold }
        }
        Field {
            id: gitName
            Layout.fillWidth: true
            placeholder: I18n.tr("Your name in commits")
            onTextChanged: SetupState.gitName = text
        }
        Field {
            Layout.fillWidth: true
            placeholder: I18n.tr("Your email in commits")
            onTextChanged: SetupState.gitEmail = text
        }
        Choice {
            Layout.fillWidth: true
            icon: "dialog-password"
            title: I18n.tr("Create an SSH key")
            detail: I18n.tr("For GitHub and servers. Copy it from System Settings › Developer.")
            selected: SetupState.sshKey
            note: selected ? "✓ Selected" : ""
            onClicked: SetupState.sshKey = !SetupState.sshKey
        }

        Text {
            Layout.topMargin: 8
            text: I18n.tr("API keys (optional; stored in your keychain, change them later with “API Keys” in Search)")
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Style.dim
            font { family: Style.font; pixelSize: 12; weight: Font.DemiBold }
        }
        Field {
            Layout.fillWidth: true
            placeholder: I18n.tr("Anthropic API key (Claude: Ask in Search, Claude Code)")
            password: true
            onTextChanged: SetupState.keys = Object.assign({}, SetupState.keys, { ANTHROPIC_API_KEY: text })
        }
        Field {
            Layout.fillWidth: true
            placeholder: I18n.tr("OpenAI API key (Codex)")
            password: true
            onTextChanged: SetupState.keys = Object.assign({}, SetupState.keys, { OPENAI_API_KEY: text })
        }
        Field {
            Layout.fillWidth: true
            placeholder: I18n.tr("Gemini API key (Gemini CLI)")
            password: true
            onTextChanged: SetupState.keys = Object.assign({}, SetupState.keys, { GEMINI_API_KEY: text })
        }
        Item { implicitHeight: 4 }
    }
}
