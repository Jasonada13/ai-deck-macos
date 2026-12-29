import AppKit

enum Destination: String {
    case bot = "Grok Bot"
    case build = "Grok Build"
    case chatGPT = "ChatGPT"

    var bundleID: String {
        switch self {
        case .bot: return "com.anysphere.sand"
        case .build: return "com.todesktop.230313mzl4w4u92"
        case .chatGPT: return "com.openai.codex"
        }
    }
    var app: URL? {
        // Some clients share a bundle ID and URL scheme with another editor.
        // Require the named client as well before handing off a draft.
        let names = self == .chatGPT ? [rawValue, "Codex"] : [rawValue]
        let roots = FileManager.default.urls(for:.applicationDirectory,in:[.localDomainMask,.userDomainMask])
        for name in names {
            for root in roots {
                let url = root.appendingPathComponent(name + ".app",isDirectory:true)
                if Bundle(url:url)?.bundleIdentifier == bundleID { return url }
            }
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:bundleID),
              names.contains(url.deletingPathExtension().lastPathComponent) else { return nil }
        return url
    }
}

enum Profile: String, CaseIterable {
    case grok = "Grok"
    case chatGPT = "ChatGPT"

    func tile(_ base: Tile, edits: [String:Edit]) -> Tile {
        var result = base
        if self == .grok {
            if base.kind == .newChat {
                result.name = "Grok Build"
                result.icon = "terminal.fill"
                result.tip = "Tap for Grok Build. Hold for Grok Bot. Check the chosen repository in the Build window."
            } else if base.id == "site.Schedule" {
                result = Library.p("Routine","clock.arrow.circlepath",.gold,"Draft a Grok Bot routine for review.","Help me design a Grok Bot routine for the task below. Propose a trigger, time zone, required connections and an example result. Wait for my confirmation before enabling anything.\n\nTask and frequency — ")
            } else if let text = base.prompt {
                result.kind = .prompt(Self.adapt(text,for:base),project:base.scoped)
            }
        }
        if let edit = edits[result.id], result.prompt != nil {
            result.name = edit.name
            result.kind = .prompt(edit.text,project:edit.project)
        }
        if result.prompt != nil || result.kind == .newChat {
            result.destination = self == .chatGPT ? .chatGPT : (result.scoped ? .build : .bot)
        }
        return result
    }

    private static func adapt(_ original: String, for tile: Tile) -> String {
        // Bot and Build have separate tools. Each request must also make sense on its own.
        var text = original
        switch tile.id {
        case "prompt.Inbox":
            text = text.replacingOccurrences(of:"Use the chief-of-staff agent to review",with:"Act as my chief of staff. Review")
        case "prompt.Unslop":
            text = text.replacingOccurrences(of:"Use the pstack:unslop skill.",with:"Cut filler, clichés and generic AI wording.")
        case "prompt.Sharpen":
            text = text.replacingOccurrences(of:"Use the pstack:sharpen skill.",with:"Clarify the goal, constraints and evidence of success.")
        case "prompt.Sheets":
            text = text.replacingOccurrences(of:"Use the google-sheets skill or the supplied spreadsheet",with:"Use the linked Google Sheet or the attached spreadsheet")
        case "prompt.Slides":
            text = text.replacingOccurrences(of:"Use the google-slides skill to plan",with:"Plan")
        case "prompt.Docs":
            text = text.replacingOccurrences(of:"Use the google-docs skill to turn",with:"Turn")
        case "prompt.Video":
            text = text.replacingOccurrences(of:"Use the video-understanding skill to analyze the supplied recording.",with:"Analyze the supplied recording if you can access it. If you cannot, ask for a transcript or screenshots.")
        case "prompt.Build":
            text = text.replacingOccurrences(of:"Use the worker agent. ",with:"")
        case "prompt.UX":
            text = text.replacingOccurrences(of:"Use the ux-researcher agent.",with:"Act as a UX researcher.")
        case "prompt.Explore":
            text = text.replacingOccurrences(of:"Use the explorer agent.",with:"Use the code-explorer subagent if available.")
        default:
            if tile.scoped && text.hasPrefix("Use the ") {
                if let end = text.range(of:" agent. ") {
                    text.replaceSubrange(end,with:" subagent if available. ")
                } else if let end = text.range(of:" skill. "), text.hasPrefix("Use the pstack:") {
                    text.replaceSubrange(end,with:" skill if available. ")
                }
            }
        }
        return text
    }
}

enum LinkFailure: String, Error {
    case missingFolder = "Project folder unavailable. Choose another project."
    case tooLong = "This draft exceeds the app’s link limit. Hold the key to copy it."
    case invalid = "This draft cannot open as a link. Hold the key to copy it."
}

extension Routes {
    static func draft(_ tile: Tile, folder: Folder?) throws -> URL {
        guard let target = tile.destination, let text = tile.prompt else { throw LinkFailure.invalid }
        let project = tile.scoped && target != .bot ? folder : nil
        if let project, !project.exists { throw LinkFailure.missingFolder }
        if target == .chatGPT {
            guard let url = chat(text,folder:project) else { throw LinkFailure.invalid }
            return url
        }
        let address: String
        var message = text
        if target == .bot {
            address = "grokbot://app/v1/prompt"
            message = text.components(separatedBy:.newlines).filter{!$0.isEmpty}.joined(separator:" ")
            guard message.utf16.count <= 1000 else { throw LinkFailure.tooLong }
        } else {
            address = "cursor://anysphere.cursor-deeplink/prompt"
            if let project {
                // Agents Window accepts text and mode only. A draft cannot change its cloud repository.
                let name = project.url.lastPathComponent
                let label: String
                if let repo = project.repository, repo != name {
                    label = "repository “" + repo + "” (local folder “" + name + "”)"
                } else { label = "project “" + name + "”" }
                message = "Target " + label + ". Check the active workspace first. If it differs, stop before making changes.\n\n" + message
            }
        }
        guard !message.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              !message.unicodeScalars.contains(where: { $0.properties.generalCategory == .format || $0.properties.isDefaultIgnorableCodePoint }) else {
            throw LinkFailure.invalid
        }
        var parts = URLComponents(string:address)!
        parts.queryItems = [URLQueryItem(name:"text",value:message)]
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
        guard let url = parts.url else { throw LinkFailure.invalid }
        guard url.absoluteString.utf8.count <= 10000 else { throw LinkFailure.tooLong }
        return url
    }
}
