package com.drahanov.purrgets.domain.calc

import kotlinx.datetime.LocalDate
import kotlinx.datetime.Month

/**
 * Times of year the cards dress up for. Each has its own art in the app (card decoration and
 * what Joe wears). Adding one: a case here, its window in [OccasionCalendar], its art in Swift.
 */
enum class Occasion { Christmas }

/** Which occasion is on, by date. Every card shows it (the app can switch them all off); nobody picks it. */
object OccasionCalendar {

    /** The occasion on [date], if any. When windows overlap, the shortest one wins: it's the more specific. */
    fun on(date: LocalDate): Occasion? =
        windows(date.year)
            .filter { date in it.range }
            .minByOrNull { it.range.endInclusive.toEpochDays() - it.range.start.toEpochDays() }
            ?.occasion

    private data class Window(val occasion: Occasion, val range: ClosedRange<LocalDate>)

    /** Windows touching [year], including ones that started the year before (the holidays run into January). */
    private fun windows(year: Int): List<Window> = listOf(year - 1, year).flatMap { start ->
        listOf(
            // The holidays: Christmas through New Year.
            Window(Occasion.Christmas, LocalDate(start, Month.NOVEMBER, 20)..LocalDate(start + 1, Month.JANUARY, 14)),
        )
    }
}
