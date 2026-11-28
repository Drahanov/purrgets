package com.drahanov.purrgets.domain.calc

import kotlinx.datetime.LocalDate
import kotlinx.datetime.Month

/**
 * Times of year the cards dress up for. Each has its own art in the app (card decoration and
 * what Joe wears). Adding one: a case here, its window in [OccasionCalendar], its art in Swift.
 */
enum class Occasion { Christmas }

/** Which occasion is on, by date. Cards with decorations on show it; nobody picks it by hand. */
object OccasionCalendar {

    /** The occasion on [date], if any. When windows overlap, the shortest one wins: it's the more specific. */
    fun on(date: LocalDate): Occasion? =
        windows(date.year)
            .filter { date in it.range }
            .minByOrNull { it.range.endInclusive.toEpochDays() - it.range.start.toEpochDays() }
            ?.occasion

    private data class Window(val occasion: Occasion, val range: ClosedRange<LocalDate>)

    private fun windows(year: Int): List<Window> = listOf(
        Window(Occasion.Christmas, LocalDate(year, Month.NOVEMBER, 20)..LocalDate(year, Month.DECEMBER, 26)),
    )
}
