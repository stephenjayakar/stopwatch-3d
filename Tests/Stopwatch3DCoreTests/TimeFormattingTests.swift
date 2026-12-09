import Testing
@testable import Stopwatch3DCore

@Suite("TimeFormatting and TimeParser")
struct TimeFormattingTests {
    @Test("Formats HMS, tenths, MMSS, and compact strings")
    func formattingOutputs() {
        #expect(TimeFormatting.formatHMS(0) == "00:00:00")
        #expect(TimeFormatting.formatHMS(-5) == "00:00:00")
        #expect(TimeFormatting.formatHMS(65.9) == "00:01:05")
        #expect(TimeFormatting.formatHMS(3661.2) == "01:01:01")
        #expect(TimeFormatting.formatTenths(12.37) == ".3")
        #expect(TimeFormatting.formatTenths(12.99) == ".9")
        #expect(TimeFormatting.formatMMSS(1499.4) == "24:59")
        #expect(TimeFormatting.formatCompact(5400) == "1h 30m")
        #expect(TimeFormatting.formatCompact(1500) == "25m")
        #expect(TimeFormatting.formatCompact(42) == "42s")
    }

    @Test("Parses colon, unit, and plain minute strings")
    func parserValidInputs() {
        #expect(TimeParser.parse("1:23:45") == 5025)
        #expect(TimeParser.parse("00:25:00.5") == 1500.5)
        #expect(TimeParser.parse("25:00") == 1500)
        #expect(TimeParser.parse("5:30") == 330)
        #expect(TimeParser.parse("1h 30m 15s") == 5415)
        #expect(TimeParser.parse("2h10m") == 7800)
        #expect(TimeParser.parse("1.5h") == 5400)
        #expect(TimeParser.parse("25m") == 1500)
        #expect(TimeParser.parse("45s") == 45)
        #expect(TimeParser.parse("25") == 1500)
        #expect(TimeParser.parse(" 12.5 ") == 750)
    }

    @Test("Rejects negative and malformed strings")
    func parserInvalidInputs() {
        #expect(TimeParser.parse("") == nil)
        #expect(TimeParser.parse("   ") == nil)
        #expect(TimeParser.parse("-10") == nil)
        #expect(TimeParser.parse("01:75:00") == nil)
        #expect(TimeParser.parse("25:99") == nil)
        #expect(TimeParser.parse("abc") == nil)
        #expect(TimeParser.parse("10x") == nil)
    }
}
