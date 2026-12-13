# Security in Osprey

What protects an Osprey computer, what the Secure edition adds for organisations, and what isn't covered yet.
No operating system is impossible to break into; the aim is that attacks are expensive, contained, recorded,
and checkable against a known baseline ([compliance.md](compliance.md)). Report a vulnerability:
[SECURITY.md](../SECURITY.md).

## Every Osprey computer

| Protection | How |
|---|---|
| Secure Boot | Stays on: signed shim, GRUB and kernel. With Secure Boot the kernel runs in lockdown (no unsigned modules, no hibernation). Optional **verified boot** also signs the initramfs and command line ([verified-boot.md](verified-boot.md)) |
| Disk encryption | On by default in the installer (LUKS2, argon2id), at least 8 characters. Turning it off is a choice you make |
| PIN unlock with the TPM | Optional (System Settings › Fingerprint & Password): a short PIN at start instead of the disk password, below |
| Firewall | ufw on from the first start: nothing comes in unless it was asked for. Phone Link and LocalSend open their ports when installed; Screen Sharing and Remote Login (SSH) while they are on. System Settings › Firewall |
| Remote Login (SSH) | Off until turned on in System Settings › Sharing: sshd doesn't even start without `/etc/osprey/remote-login`. On, people sign in with their own account (password or key; **Allow passwords** off: keys only), never as root, with an empty password or as the guest (`/etc/ssh/sshd_config.d/osprey.conf`). Each computer has its own host keys |
| Mandatory access control | AppArmor, with the profiles Debian ships (`apparmor-profiles-extra`), and profiles for Osprey's own root helpers, in complain mode until they've been tested ([below](#apparmor-profiles-for-ospreys-root-helpers)) |
| Kernel and network hardening | `/etc/sysctl.d/60-osprey-hardening.conf`: kernel pointers and logs hidden, ptrace limited to a process's own children, no kexec, no unprivileged BPF, redirects and source routing ignored, spoofed sources dropped. Override one in `/etc/sysctl.d/99-local.conf` |
| Updates | Debian security fixes install by themselves every day, with a snapshot first. Osprey's own updates come from a signed apt repository (`tools/apt-key.sh`) |
| Recovery | Btrfs snapshots before every update, bootable from GRUB; optional atomic updates and a read-only system |
| Least privilege | Osprey's root helpers (`/usr/lib/osprey/*-root`, `settings-root`) run through polkit and check every argument; changes need an administrator's password |
| Separate administrator | Optional in Setup Assistant (always in the Secure edition): your everyday account is a standard one, and an administrator account (below) makes changes |
| Sandboxed agents | `osprey-agent --sandbox`: a coding agent sees only its project (bubblewrap), with its network full, allowlisted or off |
| Privacy | No telemetry. Weather is opt-in. Cloud AI is used only with your own API key |
| Verifiable releases | `SHA256SUMS` signed with Osprey's key, a CycloneDX SBOM of every package in the ISO, and a byte-for-byte reproducible `osprey-desktop` package |

## A separate administrator account

Setup Assistant › Create Your Account › **Use a separate administrator account** (off by default; on, and
can't be turned off, in the Secure edition). Your account is then a standard one (not in the `sudo` group),
and a second account is made: full name "Administrator", account name `admin` (or `admin2`… if that's
taken), its own password of at least 8 characters, different from yours. Organisations expect this: daily
work, mail and the browser never run with the rights to change the system.

- **Installing apps and changing settings**: the password prompt names the administrator and takes its
  password; with several administrators, click the name to pick another. In a terminal use `su - admin`,
  then `sudo`. Software Update asks through the same prompt (pkexec) instead of `sudo`.
- **No automatic login as the administrator.** Setup Assistant only logs in your account automatically, and
  System Settings › Users doesn't offer another administrator (`settings-root autologin` refuses it).
- **What an administrator gets without a password** (`50-osprey.rules`: snapshot list, starting a backup or
  the update check, the firewall status) asks a standard account for the administrator's password instead.
- **Docker**: the `docker` group is as powerful as root, so installing Docker adds administrators to it but
  not a standard account. An administrator can add one on purpose: `sudo usermod -aG docker NAME`.
- **Coding agents' undo**: snapshots of `/home` can roll back anyone's files, so snapper allows only the
  `sudo` group; agents still run for a standard account, without snapshots and `osprey-agent undo`. An
  administrator can allow one person: `sudo snapper -c home set-config ALLOW_USERS=NAME`.
- **Later**: System Settings › Users turns administrator rights on or off for any account; the last
  administrator can't be removed.

## Unlocking the disk with the TPM and a PIN

In the installer (under the encryption password), or later in System Settings › Fingerprint & Password ›
Disk Encryption › Unlock with a PIN. It needs a TPM 2.0 chip and Secure Boot turned on. The installer sets it
up from the USB drive, which starts through the same signed shim and GRUB as the installed system, so the
PIN works from the first start; if setting it up fails, the install carries on with the disk password.

- **How it works.** A new key for the encrypted disk is sealed inside the TPM chip
  (`systemd-cryptenroll --tpm2-pcrs=7 --tpm2-with-pin=yes`). At start, Osprey asks for the PIN, and the TPM
  hands the key over only if the PIN is right **and** PCR 7 is what it was when the PIN was set. PCR 7 is
  the firmware's record of Secure Boot: whether it's on, and which keys it trusts.
- **Wrong PINs.** After a few wrong PINs the TPM locks itself for a while (its dictionary-attack
  protection), so a stolen laptop's PIN can't be guessed.
- **Always a way back.** The disk password stays as the recovery key. If the PIN can't be used, Osprey asks
  for the disk password exactly as before:
  - no TPM found
  - Secure Boot turned off, or a firmware update changed its keys
  - three wrong PINs, or an empty PIN

  After a firmware change, a notice at login offers to set the PIN again.
- **Kernel and Osprey updates don't break it.** Only PCR 7 is used, and updates don't change it.
- **How it boots.** Debian's initramfs-tools can't use a TPM, so Osprey adds a step before Debian's own
  (`/etc/initramfs-tools/scripts/init-premount/osprey-tpm`), using systemd's unlock tool and TPM2 plugin.
  Debian's step then finds the disk already open, or asks for the password.
- **What it protects against:**
  - A lost or stolen computer: the key can't be read off the disk or out of the chip, and the PIN can't
    be guessed.
  - Booting something other than a Secure Boot-signed chain: PCR 7 changes and the TPM refuses.
- **What it doesn't protect against on its own:** someone who changes the initramfs in the unencrypted `/boot`
  partition while you're away. Secure Boot doesn't check the initramfs, and PCR 7 doesn't record it. Such
  an attacker could catch the PIN and unlock the disk with it, as they could catch the disk password.
  **Verified boot** (optional, [verified-boot.md](verified-boot.md)) closes the unlocking part: the PIN's key is
  then tied to a signed image of kernel, initramfs and command line, and a changed one can't get it.
- **Tested** against a software TPM (`tests/tpm-unlock-swtpm.sh`): right PIN, wrong PINs, lockout, empty
  PIN, a changed PCR 7, a new PIN replacing the old one, turning it off, and the disk password still
  working. It hasn't been tried on real hardware yet.

## AppArmor profiles for Osprey's root helpers

Each helper that pkexec runs as root has a profile in `/etc/apparmor.d/`, which apparmor.service loads at
boot. A profile lists the programs a helper may run and the files it may change. A bug in a helper then
can't be turned into "anything root can do".

**They ship in complain mode** (`flags=(complain)`): AppArmor logs what a profile would block, and blocks
nothing. They haven't been tried on a booted Osprey yet, and a profile that blocks a real feature is worse than
none. They move to enforce mode after a run in a VM (below).

| Helper (profile) | Runs, confined | Runs unconfined | Changes |
|---|---|---|---|
| `settings-root` (`osprey-settings-root`) | localectl, locale-gen, systemctl, btrfs, mount, swapon, usbguard, realm; useradd, userdel, gpasswd, chpasswd (`osprey-accounts`); ufw (`osprey-ufw`); systemd-cryptenroll (its own child profile: the TPM, the disk, nothing else) | update-initramfs, update-grub, pam-auth-update | `/etc/osprey`, battery thresholds, `/etc/locale.gen` and locales, greetd's config, Setup Assistant's sudo rule (erase-all), `/etc/fstab`, `/swap`, the resume settings for GRUB and the initramfs |
| `osprey-get-root` (`osprey-get-root`) | curl, tar, zstd, lspci, systemctl; useradd, usermod (`osprey-accounts`); ufw (`osprey-ufw`) | apt-get, dpkg, debconf-set-selections, flatpak, osprey-atomic, nvidia-ctk | `/usr/local` (Ollama), NVIDIA's key and apt source |
| `snapshots` (`osprey-snapshots`) | snapper, btrfs, mount; sudo and notify-send (child profile, for the "restart" notice) | | the top-level subvolume at `/run/osprey-top` (rollback) |
| `backup-root` (`osprey-backup-root`) | btrbk, btrfs, mount, wipefs, mkfs.btrfs, udevadm, systemctl, snapper, rsync | | `/etc/osprey/backup.json`, `/var/lib/osprey/backup-status.json`, `/run/osprey-backup`, block devices, `/home` (restore) |
| `disks-root` (`osprey-disks-root`) | wipefs, sfdisk, partx, mkfs.*, the label tools, read-only fsck, smartctl, jq, cryptsetup, mount, udevadm | | block devices, its own temporary mount |

Every profile also gets the shell, the coreutils, Python and what they read (`abstractions/osprey-helper`).
`osprey-accounts` and `osprey-ufw` (`/etc/apparmor.d/osprey-helper-tools`) have no path: useradd or ufw run any
other way aren't affected. Local additions go in `/etc/apparmor.d/local/<file name>`.

**What they don't stop:**

- Package managers and the boot-file tools run unconfined. Their maintainer scripts and hooks can run
  anything, and confining them would break installs. A helper that was taken over could still have apt
  install a package.
- Block devices: `disks-root` and `backup-root` may write to any disk. The "never the disk Osprey runs from"
  check stays in their code.
- D-Bus and Unix socket rules (which services a helper may call) are written, but Debian 13's kernel doesn't
  enforce them; `apparmor_parser` says so. They apply on kernels that do.

**Getting to enforce mode.** `bash tools/apparmor-check.sh parse` checks that every profile parses (CI runs
it). Then, in a VM installed from the ISO:

1. `sudo apt install apparmor-utils`. `sudo aa-status | grep osprey-` lists 9 profiles in complain mode (7, and
   2 child profiles). Copy `tools/apparmor-check.sh` over.
2. Use every feature:
   - **System Settings:**
     - charge limit, then a restart (osprey-charge-limit.service)
     - a language and region that isn't generated yet
     - users: add one, make one an administrator, delete one (keep, then erase); automatic login on and off
     - firewall: on and off, block all, allow a port, a range and an app, delete a rule
     - hibernation on and off (Secure Boot off); automatic security updates
     - TPM unlock on and off (swtpm, Secure Boot on)
     - last, in a VM you can throw away: About › Erase All Content and Settings
     - Secure edition: allow and block a USB device; join and leave a domain
   - **osprey-get:** chromium, vscode (Flathub), docker, ollama, phone, localsend, steam, an `im-*` engine, and
     one item on a read-only atomic system.
   - **Snapshots:** list, create, roll back.
   - **Backup:**
     - erase a USB disk, then wait for the hourly run (osprey-backup.service)
     - `auto` off and on, `forget`, `restore-home`
   - **Disk Utility:**
     - erase a USB disk as ext4, btrfs, exFAT, FAT32 and NTFS, and erase one partition
     - rename and check each kind; S.M.A.R.T.
3. `sudo bash apparmor-check.sh log` counts what would have been blocked (from the kernel log, or auditd's on
   the Secure edition). `sudo aa-logprof` turns those entries into rules. Put the rules in the repo's
   profiles, not only the VM's.
4. `sudo bash apparmor-check.sh enforce`, then step 2 again. Nothing may fail, and
   `sudo journalctl -k | grep 'apparmor="DENIED"'` must stay empty (`/var/log/audit/audit.log` with auditd).
5. In the repo: `bash tools/apparmor-check.sh enforce config/includes.chroot/etc/apparmor.d`, then `parse`, then
   commit. `complain` instead of `enforce` undoes it, in the VM or the repo.

## The Secure edition (`sudo ./build.sh --secure`)

For organisations: everything above, plus:

- **Encryption is required.** The installer won't install without it, and the install engine refuses a plan
  that skips it.
- **A separate administrator account** (above): the account made in Setup Assistant is a standard one;
  setup-helper refuses to finish without the administrator.
- **Read-only system with atomic updates**: apps and system files can't be changed while Osprey runs, not by
  malware and not by mistake. Updates are prepared in a copy and switched in at a restart.
- **A strict policy** in `/etc/osprey/policy.json` (below): no cloud AI, no coding agents, no Flathub, nothing
  installed from outside Debian, no automatic login, no Remote Login (SSH), unknown USB devices blocked.
- **USBGuard**: only USB devices plugged in at the first start, and ones an administrator allows in System
  Settings › USB Devices, work. A notice says when one is blocked.
- **Audit log** (auditd, `/etc/audit/rules.d/50-osprey.rules`): accounts, sudo and polkit, Osprey's policy, USB rules,
  login settings, clock changes, kernel modules, mounts, and every use of sudo, pkexec and Osprey's root helpers.
  The rules are locked until the next restart. Read them with `sudo ausearch -k KEY -i`.
- **Central logging**: set `remoteLog` in the policy and the journal goes to your collector
  (systemd-journal-upload).
- **Directory accounts**: System Settings › Users › Network Accounts joins Active Directory or FreeIPA (realmd,
  sssd); people sign in with "Other User…" on the login screen and get a home folder at their first login.
- **Compliance scan**: `sudo /usr/lib/osprey/compliance-scan` checks the computer against a published baseline
  with OpenSCAP and writes an HTML report ([compliance.md](compliance.md)).

### The policy: `/etc/osprey/policy.json`

Root-owned; Osprey's commands check it themselves (the App Store and Settings also say what's turned off).
Anything not in the file is allowed. After changing it: `sudo osprey-policy apply`.

```json
{
  "cloudAI": false,
  "agents": false,
  "flathub": false,
  "internetInstalls": false,
  "autoLogin": false,
  "remoteLogin": false,
  "usb": "block-new",
  "remoteLog": "https://logs.example.org:19532"
}
```

| Key | Off means |
|---|---|
| `cloudAI` | Search's Ask, selected-text AI and voice questions use only local models (Ollama) |
| `agents` | `osprey-agent` and `osprey-mcp` refuse to start; agents can't be installed from the catalog |
| `flathub` | The App Store hides Flathub; `osprey-get` and its root helper refuse Flathub apps |
| `internetInstalls` | Catalog items fetched from outside Debian and Flathub are refused (mise, uv, Node, agents, Ollama, LM Studio, NVIDIA's container toolkit, Docker images) |
| `autoLogin` | Automatic login can't be turned on; `apply` turns it off |
| `remoteLogin` | Remote Login (SSH, System Settings › Sharing) can't be turned on; `apply` turns it off |
| `usb` | `"block-new"` turns on USBGuard (see above); `"allow"` turns it off |
| `remoteLog` | A URL starts sending the journal there; `""` stops it |

**What the policy can't stop.** `agents`, `flathub` and `internetInstalls` stop Osprey's own tools. A person who
can run programs can still download one into their home folder. To make that a hard boundary as well, block
the hosts at your network's proxy or firewall, or mount `/home` with `noexec`. Things that need root (system
packages, Flathub system installs, Ollama, NVIDIA's repository) are checked as root and can't be bypassed
without the administrator password.

## Not built yet

- **Verified boot by default.** `/boot` (kernel and initramfs) isn't encrypted, and Secure Boot checks the
  kernel but not the initramfs. Verified boot ([verified-boot.md](verified-boot.md)) fixes that for the PIN,
  but it's off and command-line only until it has been tried on real hardware. Showing that a start is genuine
  before the PIN is typed (so a fake prompt can't catch it) isn't built either.
- **Enforcing AppArmor profiles for Osprey's root helpers.** The five pkexec helpers have profiles, but they log
  instead of block until they've been tried on a booted Osprey ([above](#apparmor-profiles-for-ospreys-root-helpers)).
  The other root programs aren't confined: `compliance-scan` (pkexec or sudo), `setup-helper` (first-boot
  Setup Assistant), `install-engine` (the live session), and the systemd jobs `auto-update`, `power-profile` and
  `erase-all` (the second half of Erase All Content and Settings).
- **Certification.** Osprey isn't certified (Common Criteria, FIPS 140-3, DISA STIG); see
  [compliance.md](compliance.md) for what that would take. An independent security audit and a penetration
  test haven't been done.
