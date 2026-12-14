//
//  DateFormatter+Extensions.swift
//  Immich Gallery
//
//  Created by mensadi-labs on 2025-07-26.
//

import Foundation

extension DateFormatter {
    /// Formats a memory's calendar date without shifting it to the device's time zone.
    static func formatMemoryDate(_ timestamp: String, fallbackYear: Int) -> String {
        let input = DateFormatter()
        input.locale = Locale(identifier: "en_US_POSIX")
        input.timeZone = TimeZone(secondsFromGMT: 0)
        input.dateFormat = "yyyy-MM-dd"
        guard let date = input.date(from: String(timestamp.prefix(10))) else { return String(fallbackYear) }

        let output = DateFormatter()
        output.locale = Locale(identifier: "en_US")
        output.dateFormat = "MMMM d, yyyy"
        output.timeZone = TimeZone(secondsFromGMT: 0)
        return output.string(from: date)
    }

    static func formatSpecificISO8601(_ utcTimestamp: String, includeTime: Bool = true) -> String {
        // Clean the input string
        let cleanedTimestamp = utcTimestamp
            .replacingOccurrences(of: "Optional(\"", with: "")
            .replacingOccurrences(of: "\")", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.timeZone = TimeZone(abbreviation: "UTC")
        
        // Try different format options to handle both with and without fractional seconds
        let formatOptions: [ISO8601DateFormatter.Options] = [
            [.withInternetDateTime, .withFractionalSeconds],  // For formats with .000Z
            [.withInternetDateTime],                          // For formats without fractional seconds
            [.withFullDate, .withTime, .withTimeZone],       // Alternative for +00:00 format
            [.withFullDate, .withTime, .withTimeZone, .withFractionalSeconds] // Alternative with fractional seconds
        ]
        
        for options in formatOptions {
            isoFormatter.formatOptions = options
            if let date = isoFormatter.date(from: cleanedTimestamp) {
                return formatDisplayDate(date, includeTime: includeTime)
            }
        }

        let fallbackFormats = [
            "yyyyMMdd'T'HHmmss",
            "yyyyMMdd'T'HHmmss.SSS",
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm:ss.SSS",
            "yyyy:MM:dd HH:mm:ss",
            "yyyy-MM-dd"
        ]

        for dateFormat in fallbackFormats {
            let inputFormatter = DateFormatter()
            inputFormatter.locale = Locale(identifier: "en_US_POSIX")
            inputFormatter.timeZone = TimeZone(abbreviation: "UTC")
            inputFormatter.dateFormat = dateFormat

            if let date = inputFormatter.date(from: cleanedTimestamp) {
                return formatDisplayDate(date, includeTime: includeTime)
            }
        }
        
        return utcTimestamp
    }

    private static func formatDisplayDate(_ date: Date, includeTime: Bool) -> String {
        let outputFormatter = DateFormatter()
        outputFormatter.dateFormat = includeTime ? "yyyy-MMM-dd HH:mm:ss" : "yyyy-MMM-dd"
        outputFormatter.timeZone = TimeZone(abbreviation: "UTC")
        outputFormatter.locale = Locale(identifier: "en_US_POSIX")

        return outputFormatter.string(from: date).uppercased()
    }
}
