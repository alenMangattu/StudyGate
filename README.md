<div align="center">
  <img src="assets/StudyGate.png" width="116" alt="">
  <h1>StudyGate</h1>
  <p><strong>A quieter Mac for studying.</strong></p>
  <p>Keep your course materials open. Give everything else a deadline.</p>
  <p><a href="#quick-start">Quick start</a> · <a href="src/domains.json">Default websites</a> · <a href="#how-it-works">How it works</a> · <a href="#recovery">Recovery</a></p>
</div>

StudyGate is a native macOS menu bar app for a dedicated study account. Start a calculus session with your university portal, notes and graphing tools available. When it’s time to practice algorithms, unlock Codeforces for 15 minutes. When the timer ends, StudyGate closes the connection automatically.

| Access | Examples from the starter list | When available |
| --- | --- | --- |
| Always allowed | Polimi, Google Docs, ChatGPT, Gemini, Desmos | Throughout study mode |
| Computer science | Stack Overflow, GitHub, MDN | While the CS timer runs |
| Practice | Codeforces, LeetCode, AtCoder | While the practice timer runs |
| One website | A specific hostname you enter | Until its own deadline |

**You can start a session yourself.** Changing the list, granting temporary access or switching protection off requires macOS administrator approval. Closing the menu leaves protection running.

> [!IMPORTANT]
> Experimental software for a **standard** macOS account. Keep a separate administrator account available for [recovery](#recovery). StudyGate changes shared proxy settings and loads firewall rules. Apps that ignore the proxy can lose network access, including access to local devices.

## Quick start

Build on the destination Mac while signed in to the standard account. You’ll need Xcode Command Line Tools, Go 1.23 or later and Python 3.

```sh
git clone https://github.com/alenMangattu/StudyGate.git
cd StudyGate
bash src/build.sh
open StudyGate-8.pkg
```

The build runs tests, creates the book icon and packages the app and two background services. The installer is unsigned and the app is ad hoc signed. **Keep the package private.** It contains the target account’s short name and numeric ID.

1. Approve installation, then open **StudyGate** from Applications. When upgrading, quit the old menu first. The proxy restarts during installation.
2. In **Websites**, search the list or choose **Add website**. Paste a URL and choose a group. Saved rules include subdomains. The most specific rule wins.
3. Click the book in the menu bar and enable **Study mode**. Startup checks that the proxy can reach Polimi before applying firewall rules. The starter policy requires `polimi.it`.
4. With the default list and no timers active, run `bash Verify.command`. In Safari, try fresh links to Polimi and Codeforces. Only Polimi should load.

The services start at boot and remember an active session. To open the menu at sign-in, add StudyGate to **System Settings → General → Login Items & Extensions**.

### A short exception

Choose **Temporary access**, select a group or enter one hostname, then request approval. The default is **15 minutes**. Pick a preset or enter **1–1,440 minutes**. A new approval for the same target replaces its deadline. Sleep and restart do not pause the clock.

A one-site grant is exact. For example, approving `docs.example.org` leaves `forum.example.org` locked unless another rule allows it. Removing a saved rule can still leave a broader parent rule in effect.

### Optional Spotify access

After installing StudyGate, run the following from the repository root and approve the macOS prompt.

```sh
bash Allow-Spotify.command
```

The [helper](Allow-Spotify.command) adds five domains to **Always allowed** for all apps, including browsers. It moves any existing rules for these domains out of their timer groups.

- `spotify.com`
- `scdn.co`
- `spotifycdn.com`
- `spotifycdn.net`
- `spotify.net`

These rules include subdomains unless a more specific rule overrides them. They persist across restarts. To undo the change, remove the new entries in **Websites** and restore any previous timer groups.

The helper verifies saved rules only. Browser sign-in can succeed while the desktop client reports `auth:1`. StudyGate still restricts direct connections and only proxies HTTPS on port 443. Quitting the menu leaves those restrictions active.

### Optional Outlook access

For a school or work Microsoft 365 mailbox, run `bash Allow-Outlook.command` and approve the macOS prompt. Quit and reopen Outlook after verification.

The [host list](Allow-Outlook.command) covers Outlook on the web, Exchange discovery, authentication, Microsoft Graph and shared Office assets. These exceptions apply to **all apps** and include subdomains. Other Microsoft apps may also use these services. Existing timer rules for listed hosts become permanent. To reverse this, use **Websites** to remove new entries or restore their previous groups.

This is a limited selection from [Microsoft’s endpoint list](https://learn.microsoft.com/en-us/microsoft-365/networking/urls-and-ip-address-ranges?view=o365-worldwide). Your organization may require additional sign-in or attachment hosts. The helper checks saved rules without accessing your mailbox.

### Optional Webex access for Polimi

Run `bash Allow-Webex.command` and approve the macOS prompt. Reopen your meeting link from the university portal. The [helper](Allow-Webex.command) allows shared Webex services, file hosting and Cisco sign-in across apps. These domains also serve other institutions. Remove entries in **Websites** to undo the change, restoring any previous timer groups.

Test audio, video and screen sharing before class. The helper leaves firewall rules unchanged. [Cisco’s network requirements](https://help.webex.com/article/WBX000028782) include media traffic that a hostname-only HTTPS proxy may block.

## How it works

| Component | Responsibility |
| --- | --- |
| [AppKit menu](src/menu.swift) and [website editor](src/Sites.swift) | Display policy, request activation and ask macOS to authorize changes |
| [Go proxy](src/main.go) | Check the HTTPS destination and TLS server name against [domain rules](src/sites.go) and active timers |
| [Network settings](src/Proxy.swift) | Save and restore managed proxy settings when the active user changes |
| [Firewall service](src/firewall) | Check session state every five seconds and apply [PF rules](src/rules) to the study account |

Safari uses the system proxy at `127.0.0.1:18742`. No browser extension or custom root certificate is required. The proxy permits HTTPS on port 443 and rejects plain HTTP. It checks hostnames without decrypting page contents. The startup check contacts the Polimi website.

**Scope and limits.** The proxy is shared while the study account is active. Background apps in other accounts may see it until the next user switch. PF targets new outbound TCP and UDP connections for the study account outside loopback. Existing connections, cached pages, other users’ services and content hosted on allowed domains can escape filtering. The menu reports service health. Use the network check to confirm enforcement.

**Local data.** Saved domains and temporary grants live under `/Library/StudyGate` and may be readable by other local users. macOS handles administrator credentials. Keep private hostnames, generated installers and network backups out of issue reports.

## Recovery

Turn off **Study mode** with administrator approval. If the menu is unavailable, switch to the administrator account and run

```sh
sudo /Library/StudyGate/firewall off
```

If connectivity is still down, inspect **System Settings → Network → active service → Details → Proxies**. Disable only HTTP and HTTPS entries pointing to `127.0.0.1:18742` and restore your previous auto-discovery setting. Keep the proxy backup and services in place until connectivity returns.

## Development

```sh
cd src
go test ./...
go vet ./...
```

The full build also checks proxy restoration, validates PF syntax and verifies the app signature. For changes to networking, test activation, user switching, timer expiry, reboot and recovery on a dedicated test Mac before relying on them.
