# AI Deck for macOS

Turn a 15-key **Stream Deck MK.2** into a menu bar controller for coding, research, daily work and TradingView. AI Deck draws its own keys and talks to the deck over USB. It includes nine pages and two prompt profiles.

![Home keys for Grok Build, research, everyday work and navigation](docs/home.png)

[Read the five-page guide](docs/guide.pdf) · [View the TradingView key map](docs/tradingview.png)

## Set up a second Mac

You need macOS 14 or later and a recent Swift compiler from Xcode or the Command Line Tools. If needed, run `xcode-select --install` first. The build uses Apple frameworks and has no package dependencies.

```sh
git clone https://github.com/Jasonada13/ai-deck-macos.git
cd ai-deck-macos
./build.command
open "build/AI Deck.app" --args --map
```

The build compiles the app for this Mac, signs it locally and runs its checks. You can build and inspect the key map without a deck or AI apps. To keep the app outside the checkout, quit it and move **AI Deck.app** from `build` to your Applications folder. Launch that copy before setting permissions or enabling **Open at Login**.

1. Quit Elgato Stream Deck and any other copy of AI Deck before connecting the hardware. AI Deck pauses while the Elgato app is running.
2. Click the grid in the menu bar and choose **Show Key Map**. If the device stays blank, choose **Reconnect Deck**.
3. Choose **Grok** or **ChatGPT**. The AI clients and accounts are separate installs. Hold a prompt to copy it if your client does not support its draft link.
4. Open **Projects** and tap any blank slot to pin a local folder. Right-click a slot in the Mac key map to replace or unpin it. **Choose** selects a folder without pinning it. **General** clears the selection.
5. Right-click a prompt and choose **Edit prompt** to change its text, label or destination. Edits stay on this Mac and are separate for each profile.

## Daily controls

| Key | Tap | Hold for about a second |
| --- | --- | --- |
| Grok Build on Home | Open Build, using the selected folder if available | Open Grok Bot |
| A prompt | Open a draft for review | Copy the prompt to the clipboard |
| Apps on Home | Show app and website launchers | Open TradingView and switch the deck to Trading |
| Bottom-right arrow on a chart page | Switch between Trading and Drawings | Return to AI Home |

Grok Build handles coding drafts. Grok Bot handles research and work. The ChatGPT profile uses a client that handles `codex://` links. A prompt can request an agent or skill, but availability depends on the receiving app. Check the active project and review each draft before submitting it.

## TradingView

Holding **Apps** reuses a focused chart when possible or opens [Supercharts](https://www.tradingview.com/chart/) in your default browser. It sends no order shortcut. You can also right-click **Apps** in the Home key map and choose **Open TradingView**.

- For chart keys, use **Trading → Enable Accessibility** in the key map, then enable AI Deck under **System Settings → Privacy & Security → Accessibility**. This grants macOS control permission. AI drafts and page navigation work without it.
- Click inside the chart in Safari or Chrome. Try **15m** first. On-screen chart keys preview the shortcuts. The physical deck sends them.
- If a key says **Chart?**, close dialogs, release modifier keys and click the chart. Interval changes expect the English **Interval** field. Press Escape if a partial entry remains.
- **Buy and sell shortcuts can place live orders.** The four order keys require a 0.7-second hold and release. Keep [one-click trading](https://www.tradingview.com/support/solutions/43000480920-i-d-like-to-place-orders-without-having-to-confirm-them-every-time/) off and use Paper Trading for practice. The app cannot verify the active broker, quantity, order preset or attached brackets. The DOM key only toggles the panel.

## Privacy and work use

Folder pins, the selected project and edited prompts use macOS preferences under `local.aideck.macos`. The repository contains no personal folder list, login data or exported preferences. Cloning it gives you the default layout. Configure work projects locally.

Draft links pass prompt text to the selected app. Scoped Build prompts can include a folder or repository name. The ChatGPT profile can include a local path. Holding a prompt replaces the clipboard. Keep confidential material out of prompts and public commits, and use only clients and permissions approved for your workplace.

## Development

| File | What to change |
| --- | --- |
| [Library.swift](Sources/Library.swift) | Page order, labels, prompts and app launchers |
| [Grok.swift](Sources/Grok.swift) | Client discovery and draft links |
| [Controller.swift](Sources/Controller.swift) | Tap, hold, project pins and page changes |
| [Trading.swift](Sources/Trading.swift) · [ChartTarget.swift](Sources/ChartTarget.swift) | Chart bindings, focus checks and keyboard output |
| [Device.swift](Sources/Device.swift) · [Keys.swift](Sources/Keys.swift) | MK.2 USB reports and 72 × 72 key artwork |
| [Checks.swift](Sources/Checks.swift) | Offline regression checks |

The USB driver targets vendor `0x0fd9`, product `0x0080`. Other Stream Deck models and Windows require different device or platform support.

To rebuild, give the script a fresh output directory, for example `./build.command build-next`. After replacing a locally signed build, recheck Accessibility for the installed copy. To refresh the guide and key maps after changing the layout, run `./Tools/render-guide.command` before building.

Run the checks again with `"build/AI Deck.app/Contents/MacOS/AIDeck" --test`. They use temporary project folders, isolated preferences and simulated chart output. They do not send orders or require a broker.

To stop using AI Deck, disable **Open at Login** if enabled, quit it from the grid menu and remove the app. Revoke its Accessibility permission if you granted it.
