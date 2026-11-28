package com.drahanov.purrgets.data

import com.drahanov.purrgets.domain.model.Appearance
import com.drahanov.purrgets.domain.model.CountdownStyle
import com.drahanov.purrgets.domain.model.DotOptions
import com.drahanov.purrgets.domain.model.DotShape
import com.drahanov.purrgets.domain.model.Moment
import com.drahanov.purrgets.domain.model.ProgressRange
import com.drahanov.purrgets.domain.model.ProgressStyle
import com.drahanov.purrgets.domain.model.Template
import com.drahanov.purrgets.domain.model.TemplateSection
import com.drahanov.purrgets.domain.model.Theme
import com.drahanov.purrgets.domain.model.TimeSinceStyle
import com.drahanov.purrgets.domain.model.TrackerDraft
import com.drahanov.purrgets.domain.model.TrackerKind
import com.drahanov.purrgets.domain.repository.TemplateSource
import kotlinx.datetime.DateTimeUnit
import kotlinx.datetime.DayOfWeek
import kotlinx.datetime.LocalDate
import kotlinx.datetime.Month
import kotlinx.datetime.minus
import kotlinx.datetime.plus

/**
 * The built-in templates, by section. Yearly dates point to their next occurrence (today counts);
 * personal dates (a birthday, a wedding) start a little ahead and get changed in the create flow.
 */
class TemplateLibrary : TemplateSource {

    override fun templates(today: LocalDate): List<Template> = holidays(today) + seasons(today) + life(today) + habits(today) + progress(today)

    private fun holidays(today: LocalDate) = listOf(
        countdown("new-year", "New Year", next(Month.JANUARY, 1, today), CountdownStyle.Number, Theme.Tangerine),
        countdown("valentines", "Valentine's Day", next(Month.FEBRUARY, 14, today), CountdownStyle.Ring, Theme.Blush),
        countdown("st-patricks", "St Patrick's Day", next(Month.MARCH, 17, today), CountdownStyle.Number, Theme.Pine),
        countdown("easter", "Easter", nextEaster(today), dots(DotShape.Paw), Theme.Marigold),
        countdown("halloween", "Halloween", next(Month.OCTOBER, 31, today), CountdownStyle.Number, Theme.Tangerine),
        countdown("thanksgiving", "Thanksgiving", nextThanksgiving(today), CountdownStyle.Ring, Theme.Sand),
        countdown("christmas", "Christmas", next(Month.DECEMBER, 25, today), dots(DotShape.Paw), Theme.Cranberry),
        countdown("new-years-eve", "New Year's Eve", next(Month.DECEMBER, 31, today), CountdownStyle.Linear(cat = true), Theme.Paper),
    ).map { it.copy(section = TemplateSection.Holidays) }

    private fun seasons(today: LocalDate) = listOf(
        countdown("spring", "Spring", next(Month.MARCH, 20, today), CountdownStyle.Ring, Theme.Paper),
        countdown("summer", "Summer", next(Month.JUNE, 21, today), CountdownStyle.Linear(cat = true), Theme.Marigold),
        countdown("autumn", "Autumn", next(Month.SEPTEMBER, 22, today), dots(DotShape.Circle), Theme.Tangerine),
        countdown("winter", "Winter", next(Month.DECEMBER, 21, today), CountdownStyle.Number, Theme.Sand),
    ).map { it.copy(section = TemplateSection.Seasons) }

    private fun life(today: LocalDate) = listOf(
        countdown("birthday", "My birthday", today.plus(60, DateTimeUnit.DAY), CountdownStyle.Number, Theme.Marigold),
        countdown("trip", "Holiday trip", today.plus(45, DateTimeUnit.DAY), CountdownStyle.Linear(cat = true), Theme.Sky),
        countdown("wedding", "Wedding", today.plus(180, DateTimeUnit.DAY), CountdownStyle.Ring, Theme.Paper),
        countdown("concert", "Concert", today.plus(40, DateTimeUnit.DAY), CountdownStyle.Ring, Theme.Sand),
        countdown("moving", "Moving day", today.plus(30, DateTimeUnit.DAY), dots(DotShape.Square), Theme.Sand),
        countdown("new-job", "New job", today.plus(21, DateTimeUnit.DAY), CountdownStyle.Linear(cat = false), Theme.Marigold),
        countdown("exams", "Exams", today.plus(30, DateTimeUnit.DAY), dots(DotShape.Circle), Theme.Paper),
        countdown("retirement", "Retirement", today.plus(730, DateTimeUnit.DAY), CountdownStyle.Linear(cat = false), Theme.Tangerine),
    ).map { it.copy(section = TemplateSection.Life) }

    private fun habits(today: LocalDate) = listOf(
        since("days-since", "Days since", today, TimeSinceStyle.Number, Theme.Sand),
        since("no-smoking", "No smoking", today, TimeSinceStyle.Ring, Theme.Paper),
        since("no-sugar", "No sugar", today, TimeSinceStyle.Dots(DotOptions(shape = DotShape.Paw)), Theme.Marigold),
        since("alcohol-free", "Alcohol-free", today, TimeSinceStyle.Number, Theme.Tangerine),
        since("gym", "Gym streak", today, TimeSinceStyle.Dots(DotOptions(shape = DotShape.Square)), Theme.Sand),
        since("together", "Together since", today, TimeSinceStyle.Ring, Theme.Tangerine),
        since("offline", "Off social media", today, TimeSinceStyle.Number, Theme.Marigold),
    ).map { it.copy(section = TemplateSection.Habits) }

    private fun progress(today: LocalDate): List<Template> {
        val quarterStart = LocalDate(today.year, Month.entries[(today.month.ordinal / 3) * 3], 1)
        val quarterEnd = quarterStart.plus(3, DateTimeUnit.MONTH).minus(1, DateTimeUnit.DAY)
        val schoolStartYear = if (today.month.ordinal >= Month.SEPTEMBER.ordinal) today.year else today.year - 1
        return listOf(
            progress("year", "This year", ProgressRange.Year, ProgressStyle.Linear(cat = true), Theme.Tangerine),
            progress("month", "This month", ProgressRange.Month, ProgressStyle.Dots(), Theme.Sand),
            progress("week", "This week", ProgressRange.Week, ProgressStyle.Ring, Theme.Paper),
            progress("quarter", "This quarter", custom(quarterStart, quarterEnd), ProgressStyle.Linear(cat = false), Theme.Marigold),
            progress(
                "school-year", "School year",
                custom(LocalDate(schoolStartYear, Month.SEPTEMBER, 1), LocalDate(schoolStartYear + 1, Month.JUNE, 30)),
                ProgressStyle.Dots(), Theme.Sand,
            ),
            progress("pregnancy", "Pregnancy", custom(today, today.plus(280, DateTimeUnit.DAY)), ProgressStyle.Linear(cat = true), Theme.Paper),
        ).map { it.copy(section = TemplateSection.Progress) }
    }

    private fun countdown(id: String, title: String, date: LocalDate, style: CountdownStyle, theme: Theme) =
        Template(id, TrackerDraft(title, TrackerKind.Countdown(Moment(date), style), Appearance(theme)))

    private fun since(id: String, title: String, start: LocalDate, style: TimeSinceStyle, theme: Theme) =
        Template(id, TrackerDraft(title, TrackerKind.TimeSince(Moment(start), style), Appearance(theme)))

    private fun progress(id: String, title: String, range: ProgressRange, style: ProgressStyle, theme: Theme) =
        Template(id, TrackerDraft(title, TrackerKind.Progress(range, style), Appearance(theme)))

    /** Countdown dots show the days left in ink, so they run out as the day comes. */
    private fun dots(shape: DotShape) = CountdownStyle.Dots(DotOptions(shape = shape, fillPast = false))

    private fun custom(start: LocalDate, end: LocalDate) = ProgressRange.Custom(Moment(start), Moment(end))

    private fun next(month: Month, day: Int, today: LocalDate): LocalDate {
        val thisYear = LocalDate(today.year, month, day)
        return if (thisYear >= today) thisYear else LocalDate(today.year + 1, month, day)
    }

    private fun nextEaster(today: LocalDate): LocalDate {
        val thisYear = easter(today.year)
        return if (thisYear >= today) thisYear else easter(today.year + 1)
    }

    /** Western Easter Sunday (the anonymous Gregorian algorithm). */
    internal fun easter(year: Int): LocalDate {
        val a = year % 19
        val b = year / 100
        val c = year % 100
        val d = b / 4
        val e = b % 4
        val f = (b + 8) / 25
        val g = (b - f + 1) / 3
        val h = (19 * a + b - d - g + 15) % 30
        val i = c / 4
        val k = c % 4
        val l = (32 + 2 * e + 2 * i - h - k) % 7
        val m = (a + 11 * h + 22 * l) / 451
        val month = (h + l - 7 * m + 114) / 31
        val day = (h + l - 7 * m + 114) % 31 + 1
        return LocalDate(year, month, day)
    }

    private fun nextThanksgiving(today: LocalDate): LocalDate {
        val thisYear = thanksgiving(today.year)
        return if (thisYear >= today) thisYear else thanksgiving(today.year + 1)
    }

    /** US Thanksgiving: the fourth Thursday of November. */
    internal fun thanksgiving(year: Int): LocalDate {
        val first = LocalDate(year, Month.NOVEMBER, 1)
        val toThursday = (DayOfWeek.THURSDAY.ordinal - first.dayOfWeek.ordinal + 7) % 7
        return first.plus(toThursday + 21, DateTimeUnit.DAY)
    }
}
