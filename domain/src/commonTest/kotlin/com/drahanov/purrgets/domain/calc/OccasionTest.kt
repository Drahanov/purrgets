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
    fun christmasRunsFromLateNovemberToBoxingDay() {
        assertNull(OccasionCalendar.on(date("2026-11-19")))
        assertEquals(Occasion.Christmas, OccasionCalendar.on(date("2026-11-20")))
        assertEquals(Occasion.Christmas, OccasionCalendar.on(date("2026-12-26")))
        assertNull(OccasionCalendar.on(date("2026-12-27")))
    }

    @Test
    fun cardsWithDecorationsOffStayPlain() {
        val engine = TrackerEngine()
        val trip = tracker(TrackerKind.Countdown(Moment(date("2027-01-15")), CountdownStyle.Number))
        val at = at("2026-12-10T12:00")
        assertEquals(Occasion.Christmas, engine.state(trip, at, Kyiv, DotLimits.SMALL).occasion)
        val plain = trip.copy(appearance = trip.appearance.copy(decorations = false))
        assertNull(engine.state(plain, at, Kyiv, DotLimits.SMALL).occasion)
    }
}
