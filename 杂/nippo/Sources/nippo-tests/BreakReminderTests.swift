import Foundation
import NippoCore

func runBreakReminderTests() {
    func ev(_ title: String, _ h: Int, _ m: Int, minutes: Int = 60,
            attendees: [String] = ["田中"], link: String? = "https://meet.google.com/abc-defg-hij",
            allDay: Bool = false) -> MeetingEvent {
        let start = tokyoDate(2026, 10, 1, h, m)
        return MeetingEvent(id: title, title: title, start: start,
                            end: start.addingTimeInterval(TimeInterval(minutes * 60)),
                            attendees: attendees, isAllDay: allDay,
                            joinURL: link.flatMap(URL.init(string:)))
    }

    T.run("in meeting: during, and 5 min before start; not after end") {
        let events = [ev("定例", 10, 0)]
        T.expect(BreakReminder.isInMeeting(events: events, now: tokyoDate(2026, 10, 1, 10, 30)), "during")
        T.expect(BreakReminder.isInMeeting(events: events, now: tokyoDate(2026, 10, 1, 9, 56)), "right before")
        T.expect(!BreakReminder.isInMeeting(events: events, now: tokyoDate(2026, 10, 1, 9, 50)), "well before")
        T.expect(!BreakReminder.isInMeeting(events: events, now: tokyoDate(2026, 10, 1, 11, 0)), "ended")
    }

    T.run("only Google Meet events count as meetings") {
        let now = tokyoDate(2026, 10, 1, 13, 30)
        T.expect(BreakReminder.isInMeeting(events: [ev("Meet", 13, 0, attendees: [])], now: now),
                 "Meet link, no attendees")
        T.expect(!BreakReminder.isInMeeting(events: [ev("対面", 13, 0, link: nil)], now: now),
                 "attendees but no Meet link")
        T.expect(!BreakReminder.isInMeeting(events: [ev("Zoom", 13, 0, link: "https://us02web.zoom.us/j/1")],
                                            now: now), "Zoom is not a meeting here")
        T.expect(!BreakReminder.isInMeeting(events: [ev("作業", 13, 0, attendees: [], link: nil)], now: now),
                 "solo block")
    }

    T.run("desiredPrompt: ask when due, nothing in between, hide in Meet") {
        let now = tokyoDate(2026, 10, 1, 10, 0)
        let past = now.addingTimeInterval(-60), later = now.addingTimeInterval(600)
        func d(_ p: BreakReminder.Posture, due: Date, meeting: Bool = false) -> BreakReminder.Prompt? {
            BreakReminder.desiredPrompt(posture: p, now: now, dueAt: due, inMeeting: meeting)
        }
        T.expectEqual(d(.sitting, due: past), .askStand)
        T.expectEqual(d(.standing, due: past), .askSit, "standing time is up")
        T.expectEqual(d(.standing, due: later), nil, "nothing while standing")
        T.expectEqual(d(.sitting, due: later), nil, "snoozed / away → close")
        T.expectEqual(d(.sitting, due: past, meeting: true), nil, "never during Meet")
    }

    T.run("upcoming meeting: the nearest Meet starting within 10 minutes, not one already running") {
        let now = tokyoDate(2026, 10, 1, 10, 22)
        let events = [ev("定例", 10, 30), ev("1on1", 10, 25, minutes: 30), ev("対面", 10, 24, link: nil),
                      ev("午後", 13, 0), ev("進行中", 10, 0, minutes: 30)]
        T.expectEqual(BreakReminder.upcomingMeeting(events: events, now: now)?.title, "1on1",
                      "nearest Meet; no-link events and running meetings are skipped")
        T.expectEqual(BreakReminder.upcomingMeeting(events: [ev("定例", 10, 33)], now: now)?.title, nil,
                      "11 minutes away is too early")
        T.expectEqual(BreakReminder.upcomingMeeting(events: [ev("定例", 10, 32)], now: now)?.title, "定例",
                      "exactly 10 minutes counts")
        T.expectEqual(BreakReminder.upcomingMeeting(events: [ev("定例", 10, 22)], now: now)?.title, nil,
                      "starting now is not upcoming")
        T.expectEqual(BreakReminder.upcomingMeeting(events: [ev("全天", 10, 25, allDay: true)], now: now)?.title, nil,
                      "all-day events never ask")
    }

    T.run("meeting stand ask: sitting 10+ minutes, a Meet soon, not answered, not inside another meeting") {
        let now = tokyoDate(2026, 10, 1, 10, 22)
        let events = [ev("定例", 10, 30)]
        func ask(_ p: BreakReminder.Posture = .sitting, sat minutes: Double = 25,
                 in list: [MeetingEvent]? = nil, answered: Set<String> = []) -> String? {
            BreakReminder.meetingStandAsk(events: list ?? events, now: now, posture: p,
                                          sittingSince: now.addingTimeInterval(-minutes * 60),
                                          answered: answered)?.title
        }
        T.expectEqual(ask(), "定例")
        T.expectEqual(ask(sat: 10), "定例", "exactly 10 minutes of sitting")
        T.expectEqual(ask(sat: 4), nil, "just sat down after standing: don't ask to stand again")
        T.expectEqual(ask(.standing), nil, "already standing")
        T.expectEqual(ask(answered: ["定例"]), nil, "answered once, not asked again")
        T.expectEqual(ask(in: events + [ev("前の会議", 9, 30, minutes: 60)]), nil,
                      "inside another meeting: wait until it ends")
        // 連続した会議:前の会議が 10:20 に終わって 10:30 から次。間の 10 分で聞く
        let backToBack = [ev("A", 9, 30, minutes: 50), ev("B", 10, 30)]
        T.expectEqual(ask(in: backToBack), "B", "the gap between back-to-back meetings")
        T.expectEqual(ask(in: [ev("Zoom", 10, 30, link: "https://zoom.us/j/1")]), nil, "Meet only")
        // 開始前 5 分(ほかの問いは出さない時間)の中でも聞く。始まったら聞かない
        let late = tokyoDate(2026, 10, 1, 10, 27)
        T.expect(BreakReminder.isInMeeting(events: events, now: late), "the 5-minute lead hides other prompts")
        T.expectEqual(BreakReminder.meetingStandAsk(events: events, now: late, posture: .sitting,
                                                    sittingSince: late.addingTimeInterval(-25 * 60),
                                                    answered: [])?.title,
                      "定例", "still asked inside the 5-minute lead")
        let start = tokyoDate(2026, 10, 1, 10, 30)
        T.expectEqual(BreakReminder.meetingStandAsk(events: events, now: start, posture: .sitting,
                                                    sittingSince: start.addingTimeInterval(-25 * 60),
                                                    answered: [])?.title,
                      nil, "closes when the meeting starts")
    }

    T.run("desiredPrompt: calls, the stand-for-meeting ask and the quiet minute after a meeting") {
        let now = tokyoDate(2026, 10, 1, 10, 0)
        let past = now.addingTimeInterval(-60), later = now.addingTimeInterval(600)
        func d(_ p: BreakReminder.Posture, due: Date, meeting: Bool = false, call: Bool = false,
               ask: Bool = false, quiet: Date? = nil) -> BreakReminder.Prompt? {
            BreakReminder.desiredPrompt(posture: p, now: now, dueAt: due, inMeeting: meeting,
                                        inCall: call, standForMeeting: ask, quietUntil: quiet)
        }
        T.expectEqual(d(.sitting, due: past, call: true), nil, "never during a call, even when due")
        T.expectEqual(d(.sitting, due: later, ask: true), .standForMeeting, "ask before the meeting, even if not due")
        T.expectEqual(d(.sitting, due: past, meeting: true, ask: true), .standForMeeting,
                      "the ask may show in the 5 minutes before start")
        T.expectEqual(d(.sitting, due: past, call: true, ask: true), nil, "joined early: no ask")
        T.expectEqual(d(.standing, due: later, ask: true), nil, "standing: no meeting ask")
        T.expectEqual(d(.sitting, due: past, quiet: now.addingTimeInterval(30)), nil, "the minute after a meeting")
        T.expectEqual(d(.sitting, due: past, quiet: now), .askStand, "after the quiet minute")
        T.expectEqual(d(.standing, due: past, quiet: now.addingTimeInterval(30)), nil, "askSit waits too")
        T.expectEqual(d(.sitting, due: later, ask: true, quiet: now.addingTimeInterval(30)), .standForMeeting,
                      "back-to-back: the ask does not wait for the quiet minute")
    }

    T.run("a meeting whose call ended (5+ min) is over, even before its scheduled end") {
        let meeting = ev("定例", 10, 30, minutes: 60)          // 10:30–11:30
        let now = tokyoDate(2026, 10, 1, 11, 10)
        func left(_ call: DateInterval?) -> [String] {
            BreakReminder.excludingEndedEarly([meeting, ev("午後", 13, 0)], now: now, lastCall: call).map(\.title)
        }
        let call = DateInterval(start: tokyoDate(2026, 10, 1, 10, 31), end: tokyoDate(2026, 10, 1, 11, 5))
        T.expectEqual(left(call), ["午後"], "hung up at 11:05: the 10:30 meeting is over")
        T.expectEqual(left(nil), ["定例", "午後"], "not watching calls: keep the calendar")
        let dictation = DateInterval(start: tokyoDate(2026, 10, 1, 10, 50), end: tokyoDate(2026, 10, 1, 10, 51))
        T.expectEqual(left(dictation), ["定例", "午後"], "a minute of voice typing does not end a meeting")
        let before = DateInterval(start: tokyoDate(2026, 10, 1, 9, 0), end: tokyoDate(2026, 10, 1, 10, 0))
        T.expectEqual(left(before), ["定例", "午後"], "a call that ended before the meeting started")
        let overran = DateInterval(start: tokyoDate(2026, 10, 1, 10, 0), end: tokyoDate(2026, 10, 1, 10, 35))
        T.expectEqual(left(overran), ["定例", "午後"],
                      "the previous meeting's call ran into this one: this meeting goes on")
        let early = DateInterval(start: tokyoDate(2026, 10, 1, 10, 26), end: tokyoDate(2026, 10, 1, 11, 5))
        T.expectEqual(left(early), ["午後"], "joined in the 5 minutes before start: still this meeting's call")
        T.expect(BreakReminder.isInMeeting(events: [meeting], now: now), "the calendar alone still says in meeting")
        T.expect(!BreakReminder.isInMeeting(events: BreakReminder.excludingEndedEarly([meeting], now: now,
                                                                                    lastCall: call), now: now),
                 "so the stand prompt is not held until 11:30")
    }

    T.run("开完会了: only after 5+ minutes of meeting or call, and for 10 minutes") {
        let end = tokyoDate(2026, 10, 1, 11, 0)
        let says = { (since: Date?, now: Date) in
            BreakReminder.saysAfterMeeting(now: now, busySince: since, lastBusyAt: end)
        }
        T.expect(says(end.addingTimeInterval(-3600), end.addingTimeInterval(60)), "an hour-long meeting, a minute ago")
        T.expect(!says(end.addingTimeInterval(-60), end.addingTimeInterval(60)), "a minute of voice typing")
        T.expect(says(end.addingTimeInterval(-300), end.addingTimeInterval(599)), "exactly 5 minutes, 9:59 ago")
        T.expect(!says(end.addingTimeInterval(-3600), end.addingTimeInterval(600)), "10 minutes later: no longer")
        T.expect(!BreakReminder.saysAfterMeeting(now: end, busySince: nil, lastBusyAt: nil), "no meeting today")
    }

    T.run("long meetings: 45 minutes or more") {
        T.expect(BreakReminder.isLong(ev("定例", 10, 0, minutes: 45)), "45 minutes")
        T.expect(!BreakReminder.isLong(ev("朝会", 10, 0, minutes: 30)), "30 minutes")
    }

    T.run("away idle: no input during a meeting or call is not leaving the desk") {
        let now = tokyoDate(2026, 10, 1, 11, 0)
        T.expectEqual(BreakReminder.awayIdle(idle: 3600, now: now, lastBusyAt: nil), 3600, "no meeting today")
        T.expectEqual(BreakReminder.awayIdle(idle: 3600, now: now, lastBusyAt: now.addingTimeInterval(-30)), 30,
                      "listened for an hour, call ended 30 s ago")
        T.expectEqual(BreakReminder.awayIdle(idle: 200, now: now, lastBusyAt: now.addingTimeInterval(-3600)), 200,
                      "meeting long over: real idle counts")
        T.expectEqual(BreakReminder.awayIdle(idle: 100, now: now, lastBusyAt: now.addingTimeInterval(60)), 0,
                      "clock skew never goes negative")
    }
}
