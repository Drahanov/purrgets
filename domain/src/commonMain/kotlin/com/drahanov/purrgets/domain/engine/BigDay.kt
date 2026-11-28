package com.drahanov.purrgets.domain.engine

import com.drahanov.purrgets.domain.calc.CountdownStatus
import com.drahanov.purrgets.domain.model.Tracker
import com.drahanov.purrgets.domain.model.TrackerKind
import kotlinx.datetime.DatePeriod
import kotlinx.datetime.LocalDate
import kotlinx.datetime.TimeZone
import kotlinx.datetime.daysUntil
import kotlinx.datetime.plus
import kotlinx.datetime.toLocalDateTime

/** A day worth sharing: the app offers a share button on the card for that day only. */
sealed interface BigDay {
    data object Today : BigDay
    data object Tomorrow : BigDay
    /** 100, 50, 30 or 7 days to go. */
    data class DaysLeft(val days: Int) : BigDay
    /** Half the countdown or the period is behind. */
    data object Halfway : BigDay
    /** 7, 30, then every 100 days since. */
    data class DaysSince(val days: Int) : BigDay
    /** A whole number of years since. */
    data class YearsSince(val years: Int) : BigDay
}

object BigDays {
    private val DAYS_LEFT = setOf(100, 50, 30, 7)

    fun on(tracker: Tracker, value: TrackerValue, today: LocalDate, zone: TimeZone): BigDay? = when (value) {
        is TrackerValue.Countdown -> {
            val kind = tracker.kind as TrackerKind.Countdown
            val countdown = value.value
            val start = tracker.createdAt.toLocalDateTime(zone).date
            val target = kind.target.localDate(zone)
            val halfway = start.plus(DatePeriod(days = start.daysUntil(target) / 2))
            when {
                countdown.status == CountdownStatus.Today -> BigDay.Today
                countdown.status == CountdownStatus.Tomorrow -> BigDay.Tomorrow
                countdown.status == CountdownStatus.Passed -> null
                countdown.daysLeft in DAYS_LEFT -> BigDay.DaysLeft(countdown.daysLeft)
                // Only for countdowns long enough for "halfway" to mean something.
                today == halfway && start.daysUntil(target) >= 14 -> BigDay.Halfway
                else -> null
            }
        }
        is TrackerValue.TimeSince -> {
            val kind = tracker.kind as TrackerKind.TimeSince
            val start = kind.start.localDate(zone)
            val days = value.value.days
            val years = value.value.period.years
            when {
                days <= 0 -> null
                years > 0 && start.plus(DatePeriod(years = years)) == today -> BigDay.YearsSince(years)
                days == 7 || days == 30 || days % 100 == 0 -> BigDay.DaysSince(days)
                else -> null
            }
        }
        is TrackerValue.Progress -> {
            val bounds = value.value.bounds
            val halfway = (bounds.start + (bounds.end - bounds.start) / 2).toLocalDateTime(zone).date
            if (halfway == today && bounds.startDate.daysUntil(bounds.endDate) >= 14) BigDay.Halfway else null
        }
    }
}
