import Foundation

enum Page: String, CaseIterable, Identifiable {
    case home = "Home", agents = "Agents", skills = "Skills", sources = "Sources", work = "Work", apps = "Apps", projects = "Projects"
    case trading = "Trading", drawings = "Drawings"
    var isChart: Bool { self == .trading || self == .drawings }
    var id: String { rawValue }
    var intro: String {
        switch self {
        case .home: return "Choose a prompt or open a collection from the bottom row."
        case .agents: return "Ask a specialist to work on your selected project."
        case .skills: return "Use your pstack workflows for coding and writing."
        case .sources: return "Check evidence, compare options and explore primary sources."
        case .work: return "Prepare for the day and turn notes into finished work."
        case .apps: return "Tap Apps for launchers and the key map. Hold Apps on Home to open TradingView on your Mac and switch the deck to Trading."
        case .projects: return "Tap an empty slot to pin a folder on this Mac. Right-click a slot in the key map to change it. General clears the active project."
        case .trading: return "Click inside a TradingView chart first. Keep one-click trading off. Check the account, symbol, size and brackets in the ticket."
        case .drawings: return "Click inside a TradingView chart first. Tap a drawing key, then place it on the chart. Select an object before using Delete."
        }
    }
}

enum Tone: String { case blue, violet, mint, gold, aqua, rose, neutral }
enum TaskKind: Equatable {
    case chart(ChartAction)
    case prompt(String, project: Bool), page(Page), newChat, app(String), site(String), general, projectSlot(Int), choose, reveal, instructions
}
struct Tile: Equatable {
    var id: String
    var name: String
    var icon: String
    var tone: Tone
    var tip: String
    var kind: TaskKind
    var destination: Destination? = nil
    var prompt: String? { if case .prompt(let text, _) = kind { return text }; return nil }
    var scoped: Bool {
        switch kind {
        case .prompt(_, let s): return s
        case .newChat: return true
        default: return false
        }
    }
    var isTab: Bool { if case .page = kind { return true }; return false }
    var chartAction: ChartAction? { if case .chart(let action) = kind { return action }; return nil }
}

struct Folder: Equatable, Codable {
    var name: String
    var path: String
    var repository: String? = nil
    var url: URL { URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true) }
    var exists: Bool {
        var directory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) && directory.boolValue
    }
}
struct Edit: Codable, Equatable { var name: String; var text: String; var project: Bool }

enum Library {
    static let pinCount = 10
    static func p(_ name: String, _ icon: String, _ tone: Tone, _ tip: String, _ text: String, _ project: Bool = false) -> Tile {
        Tile(id: "prompt." + name, name: name, icon: icon, tone: tone, tip: tip, kind: .prompt(text,project: project))
    }
    static func tab(_ page: Page, _ icon: String, _ tone: Tone) -> Tile {
        Tile(id: "tab." + page.rawValue, name: page.rawValue, icon: icon, tone: tone, tip: page.intro, kind: .page(page))
    }
    static func agent(_ name: String, _ icon: String, _ tip: String, _ role: String, _ goal: String) -> Tile {
        p(name, icon, .blue, tip, "Use the " + role + " agent. " + goal, true)
    }
    static func skill(_ name: String, _ icon: String, _ tip: String, _ skillName: String, _ goal: String, _ scoped: Bool = true) -> Tile {
        p(name, icon, .violet, tip, "Use the pstack:" + skillName + " skill. " + goal, scoped)
    }
    static func site(_ name: String, _ icon: String, _ tone: Tone, _ tip: String, _ url: String) -> Tile {
        Tile(id: "site."+name, name: name, icon: icon, tone: tone, tip: tip, kind: .site(url))
    }
    static func app(_ name: String, _ icon: String, _ tone: Tone, _ path: String) -> Tile {
        Tile(id: "app."+name, name: name, icon: icon, tone: tone, tip: "Open " + name + " on this Mac.", kind: .app("/Applications/" + path + ".app"))
    }
    static let back = tab(.home,"house.fill",.neutral)
    static let projectTab = tab(.projects,"folder.fill",.aqua)
    static let newChat = Tile(id: "new", name: "New chat", icon: "square.and.pencil", tone: .blue, tip: "Open an empty ChatGPT chat in the selected folder.", kind: .newChat)
    static let poteto = skill("Poteto","bolt.fill","Work in Poteto Mode with a concise, verified result.","poteto-mode","Work through the task, verify the result and keep the handoff concise.\n\nTask — ")
    static let review = agent("Review","checkmark.shield","Review local changes for bugs and missed tests.","code-reviewer","Review the current working changes for regressions and missing tests. List findings by impact with file and line references. If there is no diff, ask what to review. Leave files unchanged.")
    static let test = agent("Test UI","macwindow.badge.plus","Test a real user journey and capture evidence.","e2e-runner","Exercise the flow below in the local app or a safe preview. Use a real browser for web or a simulator for native UI. Report steps, expected and actual results, and screenshots. Avoid live submissions or production writes.\n\nFlow — ")
    static let research = p("Research","magnifyingglass",.mint,"Investigate a question using current primary sources.","Research the question below using current, authoritative sources. Lead with the answer, link the evidence for each key claim and flag what remains uncertain.\n\nQuestion — ")
    static let compare = p("Compare","arrow.left.arrow.right",.mint,"Compare choices against the same criteria.","Compare the options below for my situation. Use the same criteria for each, verify current claims with sources and give a recommendation. Explain what would change the decision.\n\nOptions and constraints — ")
    static let unslop = skill("Unslop","wand.and.stars","Edit a draft while keeping your voice and facts.","unslop","Rewrite this in my voice. Preserve meaning, names, numbers and commitments. Return just the revised text.\n\n",false)
    static let reply = p("Reply","arrowshape.turn.up.left.fill",.gold,"Draft a reply for you to review.","Draft a concise reply in my voice to the message below. Answer each question, clarify the next step and avoid making commitments I did not authorize. Only show me the draft here.\n\nMessage and my notes — ")
    static let today = p("Today","sun.max.fill",.gold,"Prioritize Gmail and Calendar for today.","Use my connected Gmail and Google Calendar in read-only mode. Give me today's schedule in local time, conflicts and the three most important actions from recent email. Link the original threads and events. Flag anything awaiting my decision. If access is missing, say which source you could check. Make no changes.")
    static let pages: [Page:[Tile]] = [
        .trading: TradingLayout.trading,
        .drawings: TradingLayout.drawings,
        .home: [
            newChat, poteto, review, test, projectTab,
            research, compare, unslop, reply, today,
            tab(.agents,"person.2.fill",.blue), tab(.skills,"square.stack.3d.up.fill",.violet),
            tab(.sources,"books.vertical.fill",.mint), tab(.work,"briefcase.fill",.gold), tab(.apps,"square.grid.2x2.fill",.aqua)
        ],
        .agents: [
            back,
            agent("Explore","binoculars.fill","Locate code and trace how the pieces fit.","explorer","Trace this behavior through the repository. Cite entry points, relevant files and dependencies. Keep the investigation read-only.\n\nBehavior — "),
            agent("Plan","list.number","Break a change into testable steps.","planner","Inspect this project and propose a short implementation plan with files, dependencies, risks and acceptance checks. Wait for me before editing.\n\nGoal — "),
            agent("Design","cube","Check the architecture before building.","architect","Design the smallest maintainable architecture for the goal below. Check the current code, compare trade-offs and propose interfaces and tests. No edits yet.\n\nGoal — "),
            projectTab,
            agent("Build","hammer.fill","Implement one scoped change and run checks.","worker","Implement the scoped change below in the current project. Preserve others’ work, run relevant tests and summarize the files touched. No push or deployment.\n\nChange — "),
            agent("Fix build","wrench.and.screwdriver.fill","Reproduce and fix a build or type error.","build-error-resolver","Reproduce the failing build locally, fix the cause with the smallest change and rerun the same check. Avoid unrelated edits.\n\nFailure or command — "),
            review,
            test,
            agent("Tests","testtube.2","Add a regression test and prove the fix.","tdd-guide","Create a failing test for the described behavior, implement a focused fix and rerun relevant checks. Report the before and after.\n\nBehavior — "),
            agent("UX","rectangle.3.group","Evaluate a flow for usability and accessibility.","ux-researcher","Review this user journey on desktop and mobile where applicable. Prioritize observed friction and accessibility issues. Include evidence and concrete fixes. No edits.\n\nJourney — "),
            agent("Security","lock.shield","Check local changes for data and permission risks.","security-reviewer","Review local changes for access control, data handling and secret exposure. Omit secret values. Give prioritized defensive fixes with file references. Read only."),
            agent("Database","cylinder.split.1x2","Review schemas, SQL and Supabase access rules.","database-reviewer","Review the local schema and migration changes for PostgreSQL or Supabase. Check data loss risks, permissions, query performance and rollback. Do not connect to production or apply changes."),
            agent("Speed","speedometer","Find bottlenecks and define a baseline.","performance-optimizer","Measure the slow path locally, explain the main bottleneck and propose one improvement with a repeatable benchmark. No edits yet.\n\nSlow path — "),
            agent("Simplify","slider.horizontal.3","Simplify a change without changing behavior.","code-simplifier","Simplify the current changes without changing behavior or expanding the scope. Preserve unrelated work and verify with focused tests.\n\nScope — ")
        ],
        .skills: [
            back, poteto,
            skill("Architect","square.3.layers.3d","Sketch types and module boundaries.","architect","Sketch the key types, interfaces and module boundaries for this change before implementation.\n\nGoal — "),
            skill("Sharpen","scope","Turn an idea into a precise request.","sharpen","Rewrite the rough request as a clear, testable prompt. Keep the original scope. Return the prompt only.\n\n",false),
            projectTab,
            unslop,
            skill("Explain","point.3.connected.trianglepath.dotted","Walk through how a feature works.","how","Explain how this works in the project, from the entry point to the result. Include concrete files and one example.\n\nTopic — "),
            skill("Prove it","checkmark.seal","Verify behavior with reproducible evidence.","principle-prove-it-works","Verify this claim against the working software. Show the check, actual result, and any gap. Avoid production writes.\n\nClaim — "),
            skill("Impact","waveform.path.ecg","Find what a change could break.","blast-radius","Trace the affected callers and test the highest-risk assumption locally. Report what could break and what you verified.\n\nChange — "),
            skill("TDD","arrow.triangle.2.circlepath","Start from a failing behavioral test.","tdd","Show a failing test, implement the smallest fix, then rerun the checks.\n\nExpected behavior — "),
            skill("Solve","puzzlepiece.fill","Investigate a tricky problem systematically.","figure-it-out","Test the likely causes, keep an evidence trail and verify the solution locally.\n\nProblem — "),
            skill("Swarm","person.3.fill","Divide an investigation across agents.","swarm","Use up to three parallel agents on independent parts of this read-only investigation. Reconcile their findings in a single report.\n\nQuestion — "),
            skill("Arena","trophy.fill","Compare independent approaches.","arena","Compare two independent proposals for the same task. Explain the trade-offs and recommend one before making any changes.\n\nTask — "),
            skill("Log work","list.clipboard.fill","Keep a local record of key decisions.","show-me-your-work","Record each important decision, its evidence and how you verified the outcome. Keep the log local.\n\nTask — "),
            skill("Write","doc.text","Produce clear, practical documentation.","technical-writing","Draft clear technical documentation for the intended reader, with an example and a way to check the result.\n\nAudience and topic — ")
        ],
        .sources: [
            back, research, compare,
            p("Verify","checkmark.seal",.mint,"Check a claim against original evidence.","Fact-check the claim below against dated primary sources. Separate what is supported, contradicted and unresolved. Include direct links.\n\nClaim — "),
            p("Papers","graduationcap.fill",.mint,"Review literature and identify research gaps.","Find relevant original research papers on this question. Compare methods, sample sizes, findings and limitations. Include paper links or DOIs, distinguish preprints and identify a gap.\n\nQuestion — "),
            p("PDF","doc.richtext.fill",.mint,"Extract findings with page references.","Read the attached report. Summarize its argument, key numbers and caveats with page references. Distinguish the author's conclusions from your interpretation.\n\n"),
            p("Video","play.rectangle",.mint,"Review video with timestamps.","Use the video-understanding skill to analyze the supplied recording. Capture key moments with timestamps, what is visible or audible and any actions to take. Flag unclear sections.\n\n"),
            p("Drive","doc.text.magnifyingglass",.mint,"Find the latest information in Google Drive.","Search my connected Google Drive for the topic below. Identify the latest relevant files, summarize decisions with links, and flag conflicting versions. Keep this read-only.\n\nTopic — "),
            p("GitHub","chevron.left.forwardslash.chevron.right",.mint,"Trace issues, reviews and pull requests.","Use GitHub in read-only mode to investigate this repository, issue or pull request. Link the relevant code and discussion and identify what remains unresolved.\n\nLink or question — "),
            p("API docs","book.fill",.mint,"Check current behavior against official docs.","Check the current official documentation and release notes for this API. Identify the version, a minimal working example and any migration issues. Link the exact references.\n\nAPI and question — "),
            p("Market","chart.bar.fill",.mint,"Compare competing products and pricing.","Compare the leading alternatives for this use case. Verify features and pricing from first-party sources. Note the date, region, limits and gaps.\n\nUse case — "),
            p("Critique","questionmark.bubble.fill",.mint,"Find contrary evidence and test assumptions.","Give the strongest evidence-based case against this proposal. Identify the assumption most likely to change the decision and suggest a practical test. Link sources.\n\nProposal — "),
            p("Brief","doc.text.magnifyingglass",.mint,"Turn research into a short decision memo.","Turn these sources into a one-page decision memo. Lead with the recommendation and explain the evidence, uncertainty, alternatives and next step. Keep citations close to each claim.\n\n"),
            p("Citations","quote.bubble",.mint,"Check whether each reference supports the text.","Verify that each citation in the supplied text supports its claim. Check original sources and identify missing, outdated or misattributed evidence. Suggest precise replacements with links.\n\n"),
            p("Teach","lightbulb.fill",.mint,"Learn a topic through a concrete example.","Teach me this topic from first principles in plain English. Work through an example, flag the most common misconception and finish with one question to check my understanding.\n\nTopic — ")
        ],
        .work: [
            back, today,
            p("Inbox","tray.full.fill",.gold,"Triage recent email and identify decisions.","Use the chief-of-staff agent to review my connected Gmail inbox from the last two working days. Rank threads that need a response, list deadlines and link each thread. Draft replies here only. Leave my mailbox unchanged."),
            p("Meeting","calendar.badge.clock",.gold,"Prepare for your next calendar event.","Use my connected Google Calendar to find the next work meeting. Check relevant Gmail and Drive context. Give me the objective, attendees, outstanding decisions and three useful questions with links. Read only."),
            p("Follow up","arrow.uturn.forward",.gold,"Find unresolved requests in sent mail.","Review recent sent Gmail threads in read-only mode for requests still awaiting a response. Exclude resolved threads. Give me the original links and draft short follow-ups here. Do not send or save drafts."),
            reply, unslop,
            p("Summary","text.alignleft",.gold,"Condense a message or document.","Summarize the material below in plain English. Lead with what matters, then list the key facts, decisions and open questions. Preserve names, dates and figures.\n\n"),
            p("Actions","checklist",.gold,"Extract actions, owners and due dates.","Turn these notes into decisions, open questions and an action list with owners and deadlines. Mark missing details as unknown. Show the result here without creating tasks.\n\n"),
            p("Update","bubble.left.and.bubble.right",.gold,"Write a concise progress update.","Turn these notes into a short work update for my team. Cover progress, evidence, blockers and the next decision. Keep my tone and only show the draft here.\n\n"),
            p("Mandarin","character.bubble",.gold,"Translate between English and Mandarin.","Translate between English and Mandarin Chinese, choosing the other language. Use simplified characters for Chinese. Keep the tone natural for work and preserve names, numbers and formatting. Return only the translation.\n\n"),
            p("Sheets","tablecells.fill",.gold,"Analyze data and verify the totals.","Use the google-sheets skill or the supplied spreadsheet to inspect the data, check totals and explain trends and anomalies. Work read-only and show any useful formulas here.\n\nFile and question — "),
            p("Slides","rectangle.on.rectangle.angled",.gold,"Plan a presentation around a decision.","Use the google-slides skill to plan a clear presentation. Start with the decision the audience needs to make. Give each slide a takeaway, supporting evidence and a suggested visual. Draft the outline here first.\n\nAudience and material — "),
            p("Docs","doc.on.doc",.gold,"Draft a structured work document.","Use the google-docs skill to turn these notes into a clear document for the intended reader. Lead with the main point, preserve the evidence and mark any unknowns. Draft here before editing any shared file.\n\n"),
            p("Wrap up","moon.stars.fill",.gold,"Review the day and plan tomorrow.","Review today's Google Calendar and Gmail activity in read-only mode. Summarize decisions, open commitments and tomorrow's first three priorities. Link each source. Do not send messages or edit anything.")
        ],
        .apps: [
            back,
            app("ChatGPT","bubble.left.fill",.blue,"ChatGPT"),
            app("Claude","sun.max.fill",.gold,"Claude"),
            app("Grok Build","terminal.fill",.violet,"Grok Build"),
            app("Grok Bot","cpu.fill",.neutral,"Grok Bot"),
            site("Gmail","envelope.fill",.gold,"Open your Gmail inbox.","https://mail.google.com/mail/"),
            site("Calendar","calendar",.gold,"Open Google Calendar.","https://calendar.google.com/calendar/"),
            site("Drive","folder.fill",.gold,"Open Google Drive.","https://drive.google.com/drive/my-drive"),
            app("Outlook","envelope.open.fill",.blue,"Microsoft Outlook"),
            app("Teams","person.2.fill",.violet,"Microsoft Teams"),
            site("GitHub","chevron.left.forwardslash.chevron.right",.blue,"Open GitHub.","https://github.com/"),
            site("Vercel","triangle.fill",.neutral,"Open the Vercel dashboard.","https://vercel.com/dashboard"),
            site("Supabase","bolt.fill",.mint,"Open the Supabase dashboard.","https://supabase.com/dashboard/projects"),
            site("Schedule","clock.arrow.circlepath",.violet,"Open ChatGPT’s automation setup.","codex://automations"),
            Tile(id: "guide", name: "Key map", icon: "square.grid.3x3.fill", tone: .aqua, tip: "Show or edit the live key map on this Mac.", kind: .instructions)
        ],
        .projects: [
            back,
            Tile(id: "general", name: "General", icon: "folder.badge.minus", tone: .neutral, tip: "Clear the project for new chats.",kind:.general),
            Tile(id: "choose", name: "Choose", icon: "folder.badge.plus", tone: .aqua, tip: "Choose any project folder on this Mac.", kind:.choose),
            Tile(id: "reveal", name: "Finder", icon: "folder.fill", tone: .aqua, tip: "Show the selected project in Finder.", kind:.reveal),
            newChat
        ] + (0..<pinCount).map { index in
            Tile(id:"pin.\(index)", name:"Slot \(index+1)", icon:"folder.badge.plus", tone:.neutral,
                 tip:"Choose a folder to pin to this key on this Mac.", kind:.projectSlot(index))
        }
    ]
    static func tile(_ page: Page, _ slot: Int, _ folder: Folder?, _ changes: [String:Edit], profile: Profile = .grok, pins: [Int:Folder] = [:]) -> Tile {
        var k = profile.tile(pages[page]![slot],edits:changes)
        if case .page(.projects) = k.kind, let folder {
            k.name = String(folder.name.prefix(10))
            k.tip = "Change project • " + folder.url.path
        }
        if case .projectSlot(let index) = k.kind, let pin = pins[index] {
            let selected = folder?.url.standardizedFileURL == pin.url.standardizedFileURL
            k.name = String(pin.name.prefix(10))
            k.tip = pin.path
            k.icon = selected ? "checkmark.circle" : "folder.fill"
            k.tone = selected ? .mint : .blue
        }
        if case .general = k.kind, folder == nil {
            k.icon = "checkmark.circle"
            k.tone = .mint
        }
        return k
    }
}
