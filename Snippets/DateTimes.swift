// snippet.hide
import TOML

// snippet.show
let table = try TOMLParser.parse(
    """
    released = 2024-02-29
    alarm = 07:30:00
    meeting = 2024-02-29T14:00:00
    launch = 2024-02-29T14:00:00.250-05:00
    """)

// Local dates and times carry no time zone.
if let released = table["released"]?.localDateValue {
    print(released.year, released.month, released.day)
}

// Offset date-times convert to Unix time and print as RFC 3339.
if let launch = table["launch"]?.offsetDateTimeValue {
    print(launch)                 // 2024-02-29T14:00:00.25-05:00
    print(launch.unixSeconds)     // seconds since 1970-01-01T00:00:00Z
}

// You can also build them yourself.
let epoch = TOMLOffsetDateTime(unixSeconds: 0)
print(epoch)                      // 1970-01-01T00:00:00Z
