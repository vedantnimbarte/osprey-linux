# Compliance scan

Check an Osprey computer against a published security baseline and get a report an auditor can read. The scan
only reads the system (settings, permissions, packages, mounts); it changes nothing. It is a self-check, not a
certification.

## Run it

```sh
sudo apt install openscap-scanner ssg-debian      # if they aren't installed
sudo /usr/lib/osprey/compliance-scan                 # ANSSI BP-028 intermediary, the default
sudo /usr/lib/osprey/compliance-scan --list          # every profile the content offers
sudo /usr/lib/osprey/compliance-scan anssi_bp28_enhanced
```

`pkexec /usr/lib/osprey/compliance-scan` works too. A scan takes a few minutes (it walks the whole file system
for world-writable and unowned files). It writes `/var/lib/osprey/compliance/<date>-<profile>.html` (the report:
every rule, why it matters, what was found, how to fix it) and `.xml` (XCCDF results, for tools such as
`oscap xccdf generate fix` or a central dashboard), readable by administrators (the `sudo` group). It prints
the counts: **pass**, **fail** (a finding to fix or to accept and document), **notapplicable** (the rule
doesn't apply here, e.g. rules for a service that isn't installed). Failing rules don't make the command fail.

## The baseline: ANSSI BP-028, intermediary

OpenSCAP is the scanner; the rules come from the scap-security-guide project (Debian's `ssg-debian`, 0.1.76 in
Debian 13). It ships content for Debian 11 and 12 only, nothing for 13 yet. The Debian 12 datastream
(`/usr/share/xml/scap/ssg/content/ssg-debian12-ds.xml`) has three families of profiles:

| Profile | Rules | What it is |
|---|---|---|
| `anssi_bp28_minimal` / `intermediary` / `enhanced` / `high` | 35 / 220 / 316 / 391 | ANSSI BP-028 v2, the French national cyber-security agency's Linux hardening guide |
| `anssi_np_nt28_*` | 24–50 | The older ANSSI NT-28 guide (v1), superseded by BP-028 |
| `standard` | 44 | scap-security-guide's own short list, not a published baseline |

There is no CIS or DISA STIG profile for Debian (CIS exists in the content only for Ubuntu, as a draft, and
won't run on Debian). **ANSSI BP-028** is the recognised, government-published baseline available, and
**intermediary** is the level ANSSI recommends for most systems. `enhanced` adds AppArmor, a full audit
rule set and remote logging, and suits the Secure edition; `high` targets systems handling sensitive data and
expects hardware and procedures beyond the OS.

**Debian 12 content on Debian 13.** The rules check things that haven't changed between 12 and 13 (files,
permissions, sysctls, kernel arguments, packages, PAM, sudo, mounts), so nearly all apply as written. Only the
benchmark's platform check is tied to 12: it reads `/etc/debian_version`, and on 13 every rule would come out
"notapplicable". `compliance-scan` evaluates a temporary copy whose check accepts 12.x and 13.x; the rules
are untouched. Two caveats: the "security patches up to date" rule uses Debian 12's security feed, so it is
left unchecked (Osprey installs security updates daily by itself); and a rule whose package changed name in 13
may report wrongly. Read a surprising failure in the report before acting on it.

Rules for kernel, bootloader, sysctl, audit and AIDE settings only apply to a real machine (the content checks
that the `linux-base` package is installed and that it isn't in a container). In a container or WSL they
come out notapplicable.

## What the Secure edition should pass, and fail

Expected, not certified. Run the scan on your own installation; your configuration is what counts.

**Passes**: kernel and network hardening (`/etc/sysctl.d/60-osprey-hardening.conf`: kptr/dmesg restriction,
ptrace scope, unprivileged BPF off, BPF JIT hardening, protected links/FIFOs, no redirects or source routing,
SYN cookies); ownership and permissions of `/etc/passwd`, `shadow`, `group`, `sudoers`, system binaries; no
legacy network services (telnet, rsh, tftp, NIS, xinetd); `sudo` installed; auditd installed and running;
AppArmor installed, enabled and enforcing (enhanced); `/home` and `/var/log` on their own mounts (Btrfs
subvolumes); `/tmp` mounted `nosuid,nodev` (Debian 13's tmpfs).

**Fails, by design or not yet done**:

- **Separate partitions and mount options**: `/var`, `/var/tmp`, `/opt`, `/srv`, `/usr`, `/var/log/audit` aren't
  separate mounts, and `/home`, `/tmp`, `/var` aren't `noexec`. Osprey uses one Btrfs volume with subvolumes so
  snapshots and atomic updates cover the system as a whole. The read-only system covers much of what `nosuid`
  and `noexec` on system paths aim for; `noexec` on `/home` is a policy choice (see security.md).
- **Bootloader password** (`grub2_password`, `grub2_uefi_password`) and the extra kernel arguments BP-028 lists
  (`slab_nomerge`, `page_poison`, `pti=on`, `iommu=force`, ...): not set; some cost performance on a desktop.
- **Password and lockout policy**: no `pam_pwquality` complexity rules, no `faillock`, no 90-day root password
  expiry, no shell idle timeout (`TMOUT`); logind idle timeout and screen lock are set per user.
- **sudo hardening** BP-028 wants (`noexec`, `requiretty`, `umask 0077`, `ignore_dot`, explicit command
  lists, no `ALL` as the target user): most break ordinary desktop administration, so Osprey doesn't set them.
- **`/etc/crypttab` permissions**: the installer writes it 0644; BP-028 wants 0600 (it names the encrypted
  devices, no keys).
- **AIDE file integrity** isn't installed; Osprey relies on the read-only, atomically updated system instead.
- **`rp_filter`**: Osprey uses loose mode (2) so VPNs and multi-homed laptops work; BP-028 wants strict (1).
- **Enhanced only**: Osprey's audit rules (`50-osprey.rules`) are focused on administration, not the full syscall
  list (chmod/chown/unlink families) BP-028 enumerates; remote syslog over TLS uses journal-upload, not rsyslog.

Firewall (ufw on), disk encryption (LUKS2, required) and USBGuard aren't checked by the BP-028 profiles at all;
they are real protections the report won't credit. The report is the list of findings to fix or to accept in
your own risk assessment.

## Certifications

- **FIPS 140-3**: not available. Debian has no FIPS-validated OpenSSL, kernel crypto or libgcrypt module and no
  FIPS mode; validation is per binary build, done by a vendor (as Ubuntu Pro or RHEL do). Osprey can't claim it.
- **Common Criteria** (e.g. the General Purpose OS Protection Profile): needs a sponsor, an accredited lab, a
  security target for a frozen version, and months of evaluation. Not started.
- **DISA STIG**: there is no STIG for Debian. A US federal deployment would need DISA to publish one, or an
  agency-approved mapping of the Ubuntu or RHEL STIG to Osprey.
- **CIS Benchmark**: CIS publishes a Debian benchmark, but it isn't in Debian's scap-security-guide; it would
  need CIS's own content (CIS-CAT, membership) or a profile written for scap-security-guide.

What Osprey offers today is evidence: a reproducible scan against a public baseline, with the findings and the
reasons behind accepted deviations written down.
