import Foundation
import Testing
@testable import Quai

/// Transfers' torrents: which are shown, in which order, and what each row says.
struct TorrentsTests {
    private let english = Locale(identifier: "en_US")

    private func torrent(
        _ name: String, _ state: String = "seeding", progress: Double = 1, speeds: [Double] = [0, 0], more: String = ""
    ) throws -> Torrent {
        let json = """
        {"hash":"\(name.lowercased())","name":"\(name)","client":"qbittorrent","state":"\(state)","progress":\(progress),
         "sizeBytes":1000,"down":\(speeds[0]),"up":\(speeds[1]),"ratio":1,"removable":true\(more)}
        """
        return try JSONDecoder().decode(Torrent.self, from: Data(json.utf8))
    }

    private func names(_ torrents: [Torrent]) -> [String] { torrents.map(\.name) }

    @Test func eachFilterKeepsItsOwnStoppedBeingPausedOrUnableToGoOn() throws {
        let all = try [
            torrent("A", "downloading", progress: 0.4), torrent("B"), torrent("C", "paused"), torrent("D", "error", progress: 0.5),
        ]
        #expect(names(all.shown(.all, by: .name)) == ["A", "B", "C", "D"])
        #expect(names(all.shown(.downloading, by: .name)) == ["A"])
        #expect(names(all.shown(.seeding, by: .name)) == ["B"])
        #expect(names(all.shown(.stopped, by: .name)) == ["C", "D"])
    }

    @Test func theSearchFindsATorrentByItsNameOrItsTrackerAnyCaseOrAccent() throws {
        let all = try [
            torrent("Sintel.2010.1080p", more: #","tracker":"aurora.example""#),
            torrent("Été.2024", more: #","tracker":"lantern.example""#),
            torrent("Open.House"),
        ]
        #expect(names(all.shown(.all, search: "sintel", by: .name)) == ["Sintel.2010.1080p"])
        #expect(names(all.shown(.all, search: " ete ", by: .name)) == ["Été.2024"])
        #expect(names(all.shown(.all, search: "LANTERN", by: .name)) == ["Été.2024"])
        #expect(names(all.shown(.all, search: "  ", by: .name)).count == 3)
        #expect(all.shown(.all, search: "nothing", by: .name).isEmpty)
    }

    @Test func theSearchKeepsToWhatTheFilterAndTheFocusKeep() throws {
        let all = try [torrent("Sintel.A", "paused"), torrent("Sintel.B"), torrent("Sintel.C")]
        #expect(names(all.shown(.seeding, search: "sintel", by: .name)) == ["Sintel.B", "Sintel.C"])
        let focus = TorrentFocus(title: "Sintel", hashes: ["sintel.c"])
        #expect(names(all.shown(.all, focus: focus, search: "sintel", by: .name)) == ["Sintel.C"])
        #expect(all.shown(.all, focus: focus, search: "sintel.b", by: .name).isEmpty)
    }

    @Test func withNoneFoundTransfersSaysWhatWasSearched() {
        #expect(TorrentFilter.seeding.noneLine(search: " dune ") == "No torrent matches \u{201C}dune\u{201D}.")
        #expect(TorrentFilter.seeding.noneLine(search: " ") == "Nothing seeds right now.")
        #expect(TorrentFilter.seeding.noneLine() == "Nothing seeds right now.")
    }

    @Test func byActivityWhatComesDownFirstThenWhatGoesUpThenWhatWaitsTheStoppedLast() throws {
        let all = try [
            torrent("Paused", "paused"),
            torrent("Idle"),
            torrent("Waiting", "downloading", progress: 0.1),
            torrent("SlowUp", speeds: [0, 10]),
            torrent("FastUp", speeds: [0, 900]),
            torrent("SlowDown", "downloading", progress: 0.5, speeds: [100, 5000]),
            torrent("FastDown", "downloading", progress: 0.2, speeds: [8000, 0]),
        ]
        #expect(names(all.shown(.all, by: .activity))
            == ["FastDown", "SlowDown", "FastUp", "SlowUp", "Waiting", "Idle", "Paused"])
    }

    @Test func tiesGoByNameSoTheListNeverShufflesBetweenTwoReads() throws {
        let one = try [torrent("b"), torrent("C"), torrent("a")]
        #expect(names(one.shown(.all, by: .activity)) == ["a", "b", "C"])
        #expect(names(Array(one.reversed()).shown(.all, by: .activity)) == ["a", "b", "C"])
    }

    @Test func theOtherOrders() throws {
        let all = try [
            torrent("Old", progress: 1, more: #","addedAt":100"#),
            torrent("New", "downloading", progress: 0.3, more: #","addedAt":300"#),
            torrent("Undated", "downloading", progress: 0.6),
        ]
        #expect(names(all.shown(.all, by: .added)) == ["New", "Old", "Undated"])
        #expect(names(all.shown(.all, by: .progress)) == ["New", "Undated", "Old"])
        let sized = try JSONDecoder().decode([Torrent].self, from: Data(#"""
        [{"hash":"s","name":"Small","client":"deluge","state":"seeding","progress":1,"sizeBytes":10,"down":0,"up":0,"ratio":3,"removable":true},
         {"hash":"l","name":"Large","client":"deluge","state":"seeding","progress":1,"sizeBytes":900,"down":0,"up":0,"ratio":0.5,"removable":true}]
        """#.utf8))
        #expect(names(sized.shown(.all, by: .size)) == ["Large", "Small"])
        #expect(names(sized.shown(.all, by: .ratio)) == ["Small", "Large"])
    }

    @Test func aTitleInFocusShowsItsTorrentsAloneWhateverTheFilterKeeps() throws {
        let all = try [torrent("Dune"), torrent("Andor", "downloading", progress: 0.2), torrent("Other")]
        let focus = TorrentFocus(title: "Dune", hashes: ["dune", "andor", "gone"])
        #expect(names(all.shown(.all, focus: focus, by: .name)) == ["Andor", "Dune"])
        #expect(names(all.shown(.seeding, focus: focus, by: .name)) == ["Dune"])
        #expect(all.shown(.stopped, focus: focus, by: .name).isEmpty)
        #expect([Torrent]().shown(.all, focus: focus, by: .activity).isEmpty)
    }

    @Test func aTitlesTorrentsAreItsFocusByTheirHashesInSmallLetters() throws {
        let title = try JSONDecoder().decode(TitleTorrents.self, from: Data(#"""
        {"torrents":[{"torrent":{"hash":"AB","name":"A","ratio":1},"seasons":[]},
                     {"torrent":{"hash":"cd","name":"B","ratio":1},"seasons":[]}],"unavailable":[]}
        """#.utf8))
        #expect(title.torrents.focus(title: "Dune") == TorrentFocus(title: "Dune", hashes: ["ab", "cd"]))
    }

    @Test func aRowSaysWhatItsTorrentDoesNow() throws {
        let downloading = try torrent("A", "downloading", progress: 0.42, speeds: [8_400_000, 0], more: #","remainingSeconds":720"#)
        #expect(downloading.stateLine
            == "\(Format.percent(0.42)) · ↓ \(Format.speed(8_400_000)) · \(Format.remaining(720))")
        #expect(downloading.showsProgress)
        // Nothing coming yet: how far it is, alone.
        #expect(try torrent("A", "downloading", progress: 0).stateLine == Format.percent(0))
        #expect(try torrent("A", speeds: [0, 31_000]).stateLine == "Seeding · ↑ \(Format.speed(31_000))")
        #expect(try torrent("A").stateLine == "Seeding")
        #expect(try !torrent("A").showsProgress)
        #expect(try torrent("A", "paused", progress: 0.42).stateLine == "Paused · \(Format.percent(0.42))")
        #expect(try torrent("A", "paused").stateLine == "Paused")
        #expect(try torrent("A", "error", progress: 0.5).stateLine == "Error · \(Format.percent(0.5))")
    }

    @Test func aRowsDetailNamesTheClientOnlyInAHomeWithSeveral() throws {
        let one = try torrent("A", more: #","tracker":"aurora.example""#)
        #expect(one.detail(namesClient: false, locale: english) == "\(Format.bytes(1000)) · ratio 1.00 · aurora.example")
        #expect(one.detail(namesClient: true, locale: english) == "\(Format.bytes(1000)) · ratio 1.00 · aurora.example · qBittorrent")
        // No tracker working for it: none is said.
        #expect(try torrent("A").detail(namesClient: false, locale: english) == "\(Format.bytes(1000)) · ratio 1.00")
        let other = try JSONDecoder().decode(Torrent.self, from: Data(
            #"{"hash":"a","name":"A","client":"deluge","state":"seeding","progress":1,"sizeBytes":1,"down":0,"up":0,"ratio":1,"removable":false}"#.utf8
        ))
        #expect(![one].namesClient)
        #expect([one, other].namesClient)
        // SABnzbd's job: Usenet has no ratio to say.
        let job = try JSONDecoder().decode(Torrent.self, from: Data(
            #"{"hash":"sabnzbd_nzo_a","name":"A","client":"sabnzbd","state":"downloading","progress":0.4,"sizeBytes":1000,"down":0,"up":0,"ratio":0,"removable":true}"#.utf8
        ))
        #expect(job.detail(namesClient: false, locale: english) == Format.bytes(1000))
        #expect(job.detail(namesClient: true, locale: english) == "\(Format.bytes(1000)) · SABnzbd")
        let numbered = try JSONDecoder().decode(Torrent.self, from: Data(
            #"{"hash":"2","name":"A","client":"nzbget","state":"paused","progress":0,"sizeBytes":1000,"down":0,"up":0,"ratio":0,"removable":true}"#.utf8
        ))
        #expect(numbered.detail(namesClient: true, locale: english) == "\(Format.bytes(1000)) · NZBGet")
        // The same hash in two clients: two rows.
        #expect(one.id != other.id)
    }

    @Test func twoInstancesOfAClientAreTwoClientsEachUnderItsName() throws {
        let first = try torrent("A")
        let second = try torrent("A", more: #","instance":{"id":"qbittorrent-2","name":"Seedbox"}"#)
        #expect(first.id != second.id)
        #expect([first, second].namesClient)
        #expect(![second].namesClient)
        #expect(first.clientName == "qBittorrent")
        #expect(second.detail(namesClient: true, locale: english) == "\(Format.bytes(1000)) · ratio 1.00 · Seedbox")
        #expect([first, second].shown(.all, by: .name).count == 2)
    }

    @Test func aTorrentIsPausedWhileItGoesResumedOnceStoppedAndRemovedWhereItsClientCan() throws {
        #expect(try torrent("A", "downloading", progress: 0.4).actions == [.pause, .remove])
        #expect(try torrent("A").actions == [.pause, .remove])
        #expect(try torrent("A", "paused").actions == [.resume, .remove])
        #expect(try torrent("A", "error").actions == [.resume, .remove])
        // rTorrent deletes no file: no Remove.
        let kept = try JSONDecoder().decode(Torrent.self, from: Data(
            #"{"hash":"a","name":"A","client":"rtorrent","state":"seeding","progress":1,"sizeBytes":1,"down":0,"up":0,"ratio":1,"removable":false}"#.utf8
        ))
        #expect(kept.actions == [.pause])
        #expect(TorrentAction.remove.failureTitle == "Can't remove the torrent")
    }

    @Test func aSwipeFromTheLeadingEdgePausesOrResumesFromTheTrailingOneRemoves() throws {
        let going = try torrent("A", "downloading", progress: 0.4)
        #expect(going.actions(swiped: .leading) == [.pause])
        #expect(going.actions(swiped: .trailing) == [.remove])
        #expect(try torrent("A", "paused").actions(swiped: .leading) == [.resume])
        #expect(try torrent("A", "error").actions(swiped: .leading) == [.resume])
        // rTorrent deletes no file: nothing behind the trailing edge.
        let kept = try JSONDecoder().decode(Torrent.self, from: Data(
            #"{"hash":"a","name":"A","client":"rtorrent","state":"seeding","progress":1,"sizeBytes":1,"down":0,"up":0,"ratio":1,"removable":false}"#.utf8
        ))
        #expect(kept.actions(swiped: .leading) == [.pause])
        #expect(kept.actions(swiped: .trailing).isEmpty)
    }

    @Test func aNameWrapsAtItsDotsAndOneWithoutIsLeftAsItIs() throws {
        #expect(try torrent("Dune.2021.MULTi").wrappingName == "Dune.\u{200B}2021.\u{200B}MULTi")
        #expect(try torrent("Cosmos Laundromat").wrappingName == "Cosmos Laundromat")
    }

    @Test func transfersGoByTheConfiguredClientsEvenWithAnEmptyQueue() {
        let sab = ServiceState(service: .sabnzbd, answers: false)
        let nzb = ServiceState(service: .nzbget, answers: true)
        let torrent = ServiceState(service: .qbittorrent, answers: true)
        let jobs = TransferKind([sab, nzb, .init(service: .sonarr, answers: true)])
        #expect(jobs == .jobs)
        #expect(jobs.filters.map { $0.title(for: jobs) } == ["All", "Downloading", "Processing", "Paused"])
        #expect(jobs.filters == [.all, .downloading, .processing, .stopped])
        #expect(!jobs.sorts.contains(.ratio))
        #expect(jobs.sort(.ratio) == .activity)
        #expect(jobs.sort(.size) == .size)
        #expect([Torrent]().summary(for: jobs) == "0 jobs · ↓ \(Format.speed(0))")
        #expect(TorrentFilter.all.noneLine(kind: jobs) == "The queue is empty.")
        #expect(TorrentFilter.stopped.noneLine(kind: jobs) == "Nothing is paused.")
        #expect(TorrentFilter.all.noneLine(search: " dune ", kind: jobs) == "No job matches “dune”.")
        #expect(TransferKind([torrent]) == .torrents)
        #expect(TransferKind([sab, torrent]) == .mixed)
        for kind in [TransferKind.torrents, .mixed] {
            #expect(kind.filters == [.all, .downloading, .seeding, .stopped])
            #expect(kind.sorts == TorrentSort.allCases)
            #expect(kind.sort(.ratio) == .ratio)
        }
    }

    @Test func mixedDownloadsIncludeJobsWaitingAndProcessing() throws {
        var queued = try torrent("Queued", "downloading", progress: 0)
        queued.client = .sabnzbd
        queued.jobStage = .queued
        var processing = try torrent("Unpacking", "downloading", progress: 0.999)
        processing.client = .nzbget
        processing.jobStage = .unpacking
        let all = try [queued, processing, torrent("Active", "downloading"), torrent("Seed"), torrent("Paused", "paused")]
        #expect(names(all.shown(.downloading, kind: .mixed, by: .name)) == ["Active", "Queued", "Unpacking"])
        #expect(names(all.shown(.downloading, kind: .mixed, search: "pack", by: .name)) == ["Unpacking"])
        #expect([queued, processing].shown(.downloading, kind: .jobs, by: .name).isEmpty)
        #expect(names([queued, processing].shown(.processing, kind: .jobs, by: .name)) == ["Unpacking"])
    }

    @Test func progressSortKeepsQueuedJobsFirstEvenWithoutABar() throws {
        var queued = try torrent("Queued", "downloading", progress: 0)
        queued.client = .sabnzbd
        queued.jobStage = .queued
        var unpacking = try torrent("Unpacking", "downloading")
        unpacking.client = .nzbget
        unpacking.jobStage = .unpacking
        unpacking.stageProgress = 0.25
        let all = try [torrent("Done"), torrent("Active", "downloading", progress: 0.5), unpacking, queued]
        #expect(names(all.shown(.all, by: .progress)) == ["Queued", "Unpacking", "Active", "Done"])
    }

    @Test func aJobKeepsItsIdentityButOnlyItsCurrentStageShowsProgress() throws {
        var job = try torrent("One", "downloading", progress: 0)
        job.client = .nzbget
        let id = job.id
        job.jobStage = .queued
        #expect(job.stateLine == "Queued")
        #expect(!job.showsProgress)
        #expect(!TorrentFilter.downloading.keeps(job))
        #expect(!TorrentFilter.processing.keeps(job))
        #expect(job.actions == [.pause, .remove])
        job.progress = 0.999
        job.jobStage = .unpacking
        #expect(job.id == id)
        #expect(job.stateLine == "Unpacking")
        #expect(!job.showsProgress)
        #expect(job.actions.isEmpty)
        #expect(!TorrentFilter.downloading.keeps(job))
        #expect(TorrentFilter.processing.keeps(job))
        job.stageProgress = 0.625
        #expect(job.showsProgress)
        #expect(job.displayProgress == 0.625)
        #expect(job.stateLine == "Unpacking · \(Format.percent(0.625))")
        #expect([job].shown(.processing, search: "One", by: .progress) == [job])
        #expect(TorrentFilter.processing.noneLine(kind: .jobs) == "Nothing is processing.")
    }

    @Test func missingProcessingJobsHideAnEmptyQueueButNotAnEmptyFilter() throws {
        let read = Torrents(torrents: [], unavailable: [], processingUnavailable: [.init(id: "sabnzbd", name: "SABnzbd")])
        let note = read.processingNote(for: nil)
        #expect(!read.torrents.showsEmptyMessage(for: [], unavailable: note))
        var job = try torrent("One", "downloading")
        job.client = .sabnzbd
        let shown = [job].shown(.processing, by: .name)
        #expect([job].showsEmptyMessage(for: shown, unavailable: note))
    }

    @Test func missingProcessingJobsAreReportedOnlyForTheirClient() {
        let client = ServiceState(service: .sabnzbd, answers: true)
        let read = Torrents(torrents: [], unavailable: [], processingUnavailable: [.init(id: "sabnzbd", name: "SABnzbd")])
        #expect(read.processingNote(for: client) == "SABnzbd didn’t report which jobs are processing.")
        #expect(read.processingNote(for: .init(service: .nzbget, answers: true)) == nil)
        #expect(read.processingNote(for: nil) == read.processingNote(for: client))
    }

    @Test func beforeServicesAnswerTransfersGoesByTheClientsItCanSee() throws {
        var job = try torrent("One", "downloading")
        job.client = .nzbget
        #expect(TransferKind([], read: .init(torrents: [job], unavailable: [])) == .jobs)
        #expect(TransferKind([], read: .init(torrents: [job], unavailable: [.deluge])) == .mixed)
        #expect(TransferKind([], read: .init(torrents: [], unavailable: [.sabnzbd])) == .jobs)
        #expect(TransferKind([], read: .init(torrents: [], unavailable: [])) == .mixed)
        let other = try torrent("Two")
        #expect(TransferKind([], read: .init(torrents: [other], unavailable: [])) == .torrents)
    }

    @Test func aServiceTileKeepsOnlyItsInstancesJobs() throws {
        let client = ServiceState(service: .sabnzbd, instance: .init(id: "sabnzbd-2", name: "Second"), answers: true)
        var first = try torrent("One", "downloading", speeds: [500, 0])
        first.client = .sabnzbd
        var second = first
        second.instance = client.instance
        second.down = 1500
        let all = try [first, second, torrent("Two", speeds: [0, 200])]
        #expect(all.of(client) == [second])
        #expect(all.of(.init(service: .sabnzbd, answers: true)) == [first])
        #expect(all.of(nil) == all)
        #expect(all.of(client).summary(for: .jobs) == "1 job · ↓ \(Format.speed(1500))")
        #expect(all.summary(for: .mixed) == "3 transfers · ↓ \(Format.speed(2000)) · ↑ \(Format.speed(200))")
        #expect(first.actions == [.pause, .remove])
        #expect(first.detail(namesClient: false) == Format.bytes(1000))
    }

    @Test func theHeaderCountsThemAndAddsTheirSpeedsUp() throws {
        let all = try [torrent("A", speeds: [1000, 200]), torrent("B", speeds: [500, 0])]
        #expect(all.summary(for: .torrents) == "2 torrents · ↓ \(Format.speed(1500)) · ↑ \(Format.speed(200))")
        #expect(try [torrent("A")].summary(for: .torrents) == "1 torrent · ↓ \(Format.speed(0)) · ↑ \(Format.speed(0))")
        #expect([Torrent]().summary(for: .torrents) == "0 torrents · ↓ \(Format.speed(0)) · ↑ \(Format.speed(0))")
    }

    @Test func aSilentClientDoesNotHideAnEmptySearchOrFilter() throws {
        let read = try Torrents(torrents: [torrent("One")], unavailable: [.sabnzbd])
        let all = read.torrents
        let unavailable = read.unavailableLine()
        let search = all.shown(.all, search: "Two", by: .name)
        let filtered = all.shown(.downloading, by: .name)
        #expect(all.showsEmptyMessage(for: search, unavailable: unavailable))
        #expect(all.showsEmptyMessage(for: filtered, unavailable: unavailable))
        #expect(!all.showsEmptyMessage(for: all, unavailable: unavailable))
    }

    @Test func aSilentClientOpenedFromItsTileIsNotAnEmptyQueue() throws {
        let client = ServiceState(service: .qbittorrent, answers: false)
        var job = try torrent("One", "downloading")
        job.client = .sabnzbd
        let read = Torrents(torrents: [job], unavailable: [.qbittorrent])
        let all = read.torrents.of(client)
        #expect(all.isEmpty)
        #expect(!all.showsEmptyMessage(for: all, unavailable: read.unavailableLine(for: client)))
        #expect(all.showsEmptyMessage(for: all, unavailable: nil))
    }

    @Test func aDownloadClientThatDidntAnswerIsSaid() throws {
        let read = { (json: String) in try JSONDecoder().decode(Torrents.self, from: Data(json.utf8)) }
        #expect(try read(#"{"torrents":[],"unavailable":[]}"#).unavailableLine() == nil)
        #expect(try read(#"{"torrents":[],"unavailable":["deluge"]}"#).unavailableLine()
            == "Deluge didn't answer: the torrents it has aren't shown.")
        let silent = try read(#"{"torrents":[],"unavailable":["sabnzbd"],"unavailableNames":["Second"]}"#)
        #expect(silent.unavailableLine() == "Second didn't answer.")
        #expect(silent.unavailableLine(for: .init(service: .sabnzbd, answers: true)) == nil)
        #expect(silent.unavailableLine(for: .init(service: .sabnzbd, instance: .init(id: "sabnzbd-2", name: "Second"), answers: false)) == "Second didn't answer.")
        // Two instances of one client: each by its name.
        #expect(try read(#"{"torrents":[],"unavailable":["qbittorrent"],"unavailableNames":["Local","Seedbox"]}"#).unavailableLine()
            == "Local, Seedbox didn't answer: the torrents they have aren't shown.")
    }

    @Test func theTileOpensTransfersOnlyWithAQuaiHomeThatListsTheTorrents() {
        #expect(WhatsNew.home("3.46.0", has: WhatsNew.torrentsHome))
        #expect(!WhatsNew.home("3.45.0", has: WhatsNew.torrentsHome))
        #expect(!WhatsNew.home(nil, has: WhatsNew.torrentsHome))
    }
}
