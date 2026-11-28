package com.drahanov.purrgets.domain.engine

import com.drahanov.purrgets.domain.Kyiv
import com.drahanov.purrgets.domain.at
import com.drahanov.purrgets.domain.calc.DotLimits
import com.drahanov.purrgets.domain.date
import com.drahanov.purrgets.domain.model.CountdownStyle
import com.drahanov.purrgets.domain.model.Moment
import com.drahanov.purrgets.domain.model.TimeSinceStyle
import com.drahanov.purrgets.domain.model.TrackerKind
import com.drahanov.purrgets.domain.tracker
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class BigDayTest {
    private val engine = TrackerEngine()
    // Made 1 Oct, the day is 15 Dec: 75 days, halfway on 7 Nov.
    private val trip = TrackerKind.Countdown(Moment(date("2026-12-15")), CountdownStyle.Number)

    private fun bigDay(kind: TrackerKind, now: String) =
        engine.state(tracker(kind), at(now), Kyiv, DotLimits.SMALL).bigDay

    @Test
    fun countdownBigDays() {
        assertEquals(BigDay.Today, bigDay(trip, "2026-12-15T12:00"))
        assertEquals(BigDay.Tomorrow, bigDay(trip, "2026-12-14T12:00"))
        assertEquals(BigDay.DaysLeft(7), bigDay(trip, "2026-12-08T12:00"))
        assertEquals(BigDay.DaysLeft(30), bigDay(trip, "2026-11-15T12:00"))
        assertEquals(BigDay.DaysLeft(50), bigDay(trip, "2026-10-26T12:00"))
        assertEquals(BigDay.Halfway, bigDay(trip, "2026-11-07T12:00"))
    }

    @Test
    fun ordinaryDaysAndPassedCountdownsHaveNone() {
        assertNull(bigDay(trip, "2026-12-01T12:00"))
        assertNull(bigDay(trip, "2026-12-20T12:00"))
    }

    @Test
    fun timeSinceBigDays() {
        val sober = TrackerKind.TimeSince(Moment(date("2025-01-10")), TimeSinceStyle.Number)
        assertEquals(BigDay.DaysSince(7), bigDay(sober, "2025-01-17T12:00"))
        assertEquals(BigDay.DaysSince(100), bigDay(sober, "2025-04-20T12:00"))
        assertEquals(BigDay.YearsSince(1), bigDay(sober, "2026-01-10T12:00"))
        assertEquals(BigDay.DaysSince(500), bigDay(sober, "2026-05-25T12:00"))
        assertNull(bigDay(sober, "2025-01-10T12:00"))
        assertNull(bigDay(sober, "2025-02-01T12:00"))
    }
}
