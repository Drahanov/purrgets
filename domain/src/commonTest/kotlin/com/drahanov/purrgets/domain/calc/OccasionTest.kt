package com.drahanov.purrgets.domain.calc

import com.drahanov.purrgets.domain.Kyiv
import com.drahanov.purrgets.domain.at
import com.drahanov.purrgets.domain.date
import com.drahanov.purrgets.domain.engine.TrackerEngine
import com.drahanov.purrgets.domain.model.CountdownStyle
import com.drahanov.purrgets.domain.model.Moment
import com.drahanov.purrgets.domain.model.TrackerKind
import com.drahanov.purrgets.domain.tracker
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class OccasionTest {
    @Test
    fun theHolidaysRunFromLateNovemberToMidJanuary() {
        assertNull(OccasionCalendar.on(date("2026-11-19")))
        assertEquals(Occasion.Christmas, OccasionCalendar.on(date("2026-11-20")))
        assertEquals(Occasion.Christmas, OccasionCalendar.on(date("2026-12-31")))
        assertEquals(Occasion.Christmas, OccasionCalendar.on(date("2027-01-01")))
        assertEquals(Occasion.Christmas, OccasionCalendar.on(date("2027-01-14")))
        assertNull(OccasionCalendar.on(date("2027-01-15")))
        assertNull(OccasionCalendar.on(date("2027-07-01")))
    }

    @Test
    fun everyCardFollowsTheOccasion() {
        val trip = tracker(TrackerKind.Countdown(Moment(date("2027-02-15")), CountdownStyle.Number))
        val engine = TrackerEngine()
        assertEquals(Occasion.Christmas, engine.state(trip, at("2026-12-10T12:00"), Kyiv, DotLimits.SMALL).occasion)
        assertNull(engine.state(trip, at("2027-02-01T12:00"), Kyiv, DotLimits.SMALL).occasion)
    }
}
