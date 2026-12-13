import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"
import "ports.js" as P

// Developer: Git (name, email, HTTPS passwords in the keyring, signing commits with the SSH key), the SSH
// key, GitHub sign-in (gh), dotfiles (chezmoi), Developer Mode (settings-root developer-mode) and the
// ports programs listen on. Re-read every few seconds while the page is open, so a GitHub sign-in or
// a server started in a terminal shows up here by itself.
Page {
    id: page
    title: I18n.tr("Developer")

    readonly property string helper: "/usr/lib/osprey/git-credential-keyring"
    readonly property string pubKey: Theme.home + "/.ssh/id_ed25519.pub"
    property string gitName: ""
    property string gitEmail: ""
    property string fullName: ""          // the account's full name, the Git name until one is saved
    property bool keyring: false
    property bool signing: false
    property string sshKey: ""
    property bool devMode: false
    property string ghUser: ""
    property var ports: []

    Process {
        id: probe
        running: true
        command: ["sh", "-c", 'g() { git config --global "$1"; echo @@; }; g user.name; g user.email; g credential.helper; g commit.gpgsign; g gpg.format; '
                            + 'cat "$1" 2>/dev/null; echo @@; getent passwd "$(id -un)" | cut -d: -f5 | cut -d, -f1; echo @@; '
                            + '/usr/sbin/sysctl -n kernel.yama.ptrace_scope kernel.perf_event_paranoid kernel.dmesg_restrict', "sh", page.pubKey]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.split("@@\n").map(s => s.trim())
                page.gitName = f[0] ?? ""
                page.gitEmail = f[1] ?? ""
                page.keyring = f[2] === page.helper
                page.signing = f[3] === "true" && f[4] === "ssh"
                page.sshKey = f[5] ?? ""
                page.fullName = f[6] ?? ""
                const s = (f[7] ?? "").split("\n")
                page.devMode = s[0] === "0" && Number(s[1]) <= 1 && s[2] === "0"
            }
        }
    }
    // "✓ Logged in to github.com account NAME (keyring)"; older gh: "… as NAME".
    Process {
        id: gh
        running: true
        command: ["sh", "-c", "gh auth status --hostname github.com 2>&1"]
        stdout: StdioCollector { onStreamFinished: { const m = /Logged in to github\.com (?:account|as) (\S+)/.exec(text); page.ghUser = m ? m[1] : "" } }
    }
    // ss shows the program only for this account's processes; those get Stop.
    Process {
        id: listening
        running: true
        command: ["ss", "-tulpnH"]
        stdout: StdioCollector { onStreamFinished: page.ports = P.parse(text) }
    }
    Timer {
        interval: 3000; running: true; repeat: true
        // Signed in: gh checks the token online, so not every few seconds.
        onTriggered: { probe.running = true; listening.running = true; if (!page.ghUser) gh.running = true }
    }

    Command { id: git; onDone: probe.running = true }
    Command { id: keygen; onDone: { probe.running = true; passphrase.text = "" } }
    Command { id: dev; onDone: probe.running = true }
    Command { id: stop; onDone: listening.running = true }

    function saveGit() {
        git.run(["sh", "-c", '[ -z "$1" ] || git config --global user.name "$1"; [ -z "$2" ] || git config --global user.email "$2"',
                 "sh", nameField.text.trim(), emailField.text.trim()])
    }

    // ---------------------------------------------------------------- Git
    Header { text: I18n.tr("Git") }
    Group {
        SRow {
            label: I18n.tr("Name")
            Field { id: nameField; implicitWidth: 240; text: page.gitName || page.fullName; onAccepted: save.clicked() }
        }
        SRow {
            label: I18n.tr("Email")
            Field { id: emailField; implicitWidth: 240; text: page.gitEmail; placeholder: "you@example.com"; onAccepted: save.clicked() }
            Button {
                id: save
                text: I18n.tr("Save")
                enabled: !git.running && nameField.text.trim() !== "" && /^([^\s@]+@[^\s@]+)?$/.test(emailField.text.trim())
                         && (nameField.text.trim() !== page.gitName || emailField.text.trim() !== page.gitEmail)
                onClicked: if (enabled) page.saveGit()
            }
        }
        SRow {
            label: I18n.tr("Keep passwords in the keyring")
            detail: I18n.tr("Git remembers the passwords and tokens you use for HTTPS repositories, locked with your login.")
            Toggle {
                checked: page.keyring
                enabled: !git.running
                onToggled: on => git.run(on ? ["git", "config", "--global", "--replace-all", "credential.helper", page.helper]
                                            : ["git", "config", "--global", "--unset-all", "credential.helper"])
            }
        }
        SRow {
            visible: page.sshKey !== ""
            label: I18n.tr("Sign commits with your SSH key")
            detail: I18n.tr("For a Verified badge on GitHub, add the key there as a signing key too.")
            Toggle {
                checked: page.signing
                enabled: !git.running
                onToggled: on => git.run(on ? ["sh", "-c", 'git config --global gpg.format ssh && git config --global user.signingkey "$1" && git config --global commit.gpgsign true', "sh", page.pubKey]
                                            : ["git", "config", "--global", "--unset-all", "commit.gpgsign"])
            }
        }
    }
    Caption { visible: git.error !== ""; text: git.error; color: Theme.red }

    // ---------------------------------------------------------------- SSH key
    Header { text: I18n.tr("SSH Key") }
    Group {
        SRow {
            visible: page.sshKey !== ""
            label: "id_ed25519.pub"
            detail: page.sshKey
            Button { text: I18n.tr("Copy"); onClicked: Quickshell.execDetached(["wl-copy", page.sshKey]) }
        }
        SRow {
            visible: page.sshKey === ""
            label: I18n.tr("No SSH key yet")
            detail: I18n.tr("GitHub and servers use it to know it's you. A passphrase protects the key if someone copies it.")
            Field { id: passphrase; implicitWidth: 180; echoMode: TextInput.Password; placeholder: I18n.tr("Passphrase (optional)"); onAccepted: create.clicked() }
            Button {
                id: create
                text: I18n.tr("Create SSH Key")
                enabled: !keygen.running
                // The passphrase goes to the helper's stdin, never on a command line.
                onClicked: if (enabled) keygen.run(["/usr/lib/osprey/ssh-key-create", page.gitEmail, passphrase.text ? "--passphrase" : ""], passphrase.text)
            }
        }
    }
    Caption { visible: keygen.error !== ""; text: keygen.error; color: Theme.red }

    // ---------------------------------------------------------------- GitHub
    Header { text: I18n.tr("GitHub") }
    Group {
        SRow {
            label: page.ghUser ? I18n.tr("Signed in as %1", page.ghUser) : I18n.tr("Not signed in")
            detail: page.ghUser ? I18n.tr("gh and Git use this account.") : I18n.tr("Signs in with your browser, and offers to add your SSH key to GitHub.")
            Button {
                visible: !page.ghUser
                text: I18n.tr("Sign In to GitHub…")
                onClicked: Quickshell.execDetached(["osprey-terminal", "--title", "GitHub", "--hold", "--",
                                                   "gh", "auth", "login", "--hostname", "github.com", "--web", "--git-protocol", "ssh"])
            }
        }
    }

    // ---------------------------------------------------------------- dotfiles
    Header { text: I18n.tr("Dotfiles") }
    Group {
        SRow {
            label: I18n.tr("Restore Dotfiles")
            detail: I18n.tr("Your settings files from a Git repository, set up with chezmoi.")
            Field { id: dotfiles; implicitWidth: 240; placeholder: "https://github.com/you/dotfiles"; onAccepted: restore.clicked() }
            Button {
                id: restore
                text: I18n.tr("Restore Dotfiles…")
                // Never starting with "-": it would be an option to chezmoi.
                enabled: /^[A-Za-z0-9]\S*$/.test(dotfiles.text.trim())
                onClicked: if (enabled) Quickshell.execDetached(["osprey-terminal", "--title", "Dotfiles", "--hold", "--", "sh", "-c",
                    'osprey-get installed chezmoi || osprey-get install chezmoi || exit; PATH="$HOME/.local/bin:$PATH" chezmoi init --apply "$1"',
                    "sh", dotfiles.text.trim()])
            }
        }
    }

    // ---------------------------------------------------------------- developer mode
    Header { text: I18n.tr("Developer Mode") }
    Group {
        SRow {
            label: I18n.tr("Developer Mode")
            detail: I18n.tr("Debuggers can attach to running apps, perf can profile the whole system and every app can read the kernel log. Any app you run gets the same powers, so a harmful one could read what other apps hold, like passwords. Turn it off when you're done.")
            Toggle { checked: page.devMode; enabled: !dev.running; onToggled: on => dev.root(["developer-mode", on ? "on" : "off"]) }
        }
    }
    Caption { visible: dev.error !== ""; text: dev.error; color: Theme.red }

    // DevDomains {} — local .osprey domains and HTTPS, added by that change

    // ---------------------------------------------------------------- ports
    Header { text: I18n.tr("Ports in Use") }
    Group {
        Repeater {
            model: page.ports
            delegate: SRow {
                required property var modelData
                label: modelData.port + (modelData.proto === "udp" ? " (UDP)" : "")
                detail: (modelData.name ? modelData.name + " · " : "") + (modelData.local ? I18n.tr("This computer only") : I18n.tr("Network"))
                Button { visible: modelData.pid > 0; text: I18n.tr("Stop"); enabled: !stop.running; onClicked: stop.run(["kill", String(modelData.pid)]) }
            }
        }
        SRow { visible: page.ports.length === 0; label: I18n.tr("Nothing is listening for connections.") }
    }
    Caption { visible: stop.error !== ""; text: stop.error; color: Theme.red }
    Caption { text: I18n.tr("Network means other computers can connect, if the firewall lets them in. Programs of the system and other accounts show without a name.") }
}
