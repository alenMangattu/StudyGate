# StudyGate

A macOS menu bar app for a dedicated study account. Start with a mathematics allowlist and grant two-hour exceptions for programming or individual sites. The bundled policy includes Politecnico di Milano resources.

**Experimental.** The proxy has been tested on Apple Silicon. Live firewall enforcement is unverified. Keep a separate administrator account available for recovery.

## Build

On the target Mac, run the following from the repository root as the standard study user. Install Xcode command line tools, Go 1.23 or later and Python 3 first. The study browser uses Brave in /Applications.

```sh
bash src/build.sh
```

The script generates StudyGate.pkg for the current account. To target a different local standard account, pass its short name as the first argument. Build on the destination Mac because the package embeds that account’s name and numeric ID. Keep the generated package private. To customize the site lists, edit the groups in src/main.go before building.
 No administrator password is stored by StudyGate. The package is locally built and unsigned. The menu app has an ad hoc signature. There is no Developer ID signature or notarization.

## Architecture

```text
Study menu ── macOS admin prompt ──► root command
                                       │
                    ┌──────────────────┴────────────────────┐
                    ▼                                       ▼
          grants.json (expiry times)               PF rules for study UID
                    │                                       │
 Brave study profile or proxy-aware app                     │
                    │                                       │
                    ▼                                       ▼
      127.0.0.1 port 18742 HTTPS proxy          Other direct TCP/UDP traffic
          runs as _www via launchd              from the study account is targeted for
                    │                          blocking outside loopback
         ┌──────────┴────────────┐
     Approved host        Other destinations
     matching TLS name    Denied
         │
     Internet
```

The proxy handles HTTPS CONNECT on port 443, compares the requested host with the TLS ClientHello name and forwards encrypted traffic. It installs no root certificate. It cannot see URLs inside HTTPS, distinguish coursework from entertainment on the same host, or remove cached material. The service listens on loopback and other local accounts can reach it. It does not configure their browsers.

| Access | Sites | Lifetime |
|---|---|---|
| Math | Polimi, Google Search and Scholar, Drive, Docs, ChatGPT, Gemini, Claude, Wolfram Alpha, Desmos, GeoGebra, Overleaf, arXiv, English and Italian Wikipedia, supporting login and asset hosts | Default |
| CS | Stack Overflow, Stack Exchange, GitHub, Python, MDN, C++, Oracle, Go and Rust documentation | 2 hours |
| Practice | Codeforces, LeetCode and AtCoder | 2 hours |
| Custom | One exact hostname | 2 hours |

See src/main.go for all hostnames. Group entries cover subdomains. Separate grants can overlap. A grant starts immediately on approval. Reapproving a group sets a new two-hour deadline. Each change requests macOS administrator authorization. macOS controls authentication and may reuse authorization. Any authorized administrator can approve. StudyGate ignores expired entries, checks temporary connections every second and sets a connection deadline. Expired timestamps are pruned on the next change. Closing the menu leaves the services running.

## Setup and verification

1. Save your work. Keep access to a separate administrator account. Check the source before installation. If macOS refuses the package, keep system security enabled. The source can be built locally with Xcode tools, Go 1.23 or later and Python 3 using `bash src/build.sh`.
2. Run StudyGate.pkg once and authorize the installation. It adds /Applications/StudyGate.app, /Library/StudyGate and two local.studygate LaunchDaemons. The firewall starts off. Open StudyGate from Applications as the study user. Optionally add the menu app to Open at Login.
3. Choose **Open study browser**. This starts Brave with a separate profile. Verify WeBeep sign-in, your course materials and AI logins. Check YouTube and Codeforces are denied. Some sites need additional authentication or asset domains. Approve missing hosts individually. Other proxy-aware apps can use the HTTP proxy at 127.0.0.1 on port 18742 for HTTPS.
4. Test **CS**, **Practice** and **End all exceptions**. Recheck with a fresh page. The menu shows the earliest remaining time and individual expiry times.
5. Only after these checks, select **Enable firewall for this account**. Expect other browsers, native apps, syncing, local network devices and possibly Codex to lose connectivity. Reopen apps to close pre-existing connections. Test a new direct request from the study account with `curl --noproxy '*' --max-time 8 https://example.com`. It should fail. Verify the study browser still reaches Polimi. Verify direct access in the administrator account and repeat after reboot. If direct access still works, treat enforcement as incomplete.
6. The menu displays requested state from a runtime marker. It does not monitor the effective kernel rules. PF activation uses the stock macOS com.apple wildcard anchor, a private child ruleset and a PF enable token. Changes to the host firewall, system updates, existing connections, VPNs, system services running as other users, local relays or cached content can affect coverage. This is a focus tool, not a tamper-proof security boundary. Do not rely on it for untrusted users. Non-proxy apps do not automatically gain access to approved sites.

## Recovery

Choose **Turn off firewall** and authorize. If the menu is unavailable, sign in as an administrator and run this in Terminal.

```sh
sudo /Library/StudyGate/firewall off
```

This removes the startup flag, clears only StudyGate's PF rules, releases its PF token and resets grants. Quit the study browser and open your regular browser. If needed, reboot after disabling. Do not flush the global firewall.

## Checks completed before installation

The package payload, ownership of the privileged commands, menu signature, shell syntax and IPv4/IPv6 rule syntax were checked. Proxy tests covered permitted and denied sites, mismatched TLS names, permission checks and accelerated expiry with temporary state. Installation, the native admin prompt, kernel enforcement, full browser logins and reboot behavior still require an administrator-assisted test.
