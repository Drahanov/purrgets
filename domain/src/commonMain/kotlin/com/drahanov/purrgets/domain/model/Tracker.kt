package com.drahanov.purrgets.domain.model

import kotlin.time.Instant
import kotlin.uuid.Uuid

typealias TrackerId = String

fun randomTrackerId(): TrackerId = Uuid.random().toString()

data class Tracker(
    val id: TrackerId,
    val title: String,
    val kind: TrackerKind,
    val appearance: Appearance = Appearance.Default,
    val createdAt: Instant,
    val updatedAt: Instant,
)

/** The tracker type with its dates and its style. Each type only accepts its own styles. */
sealed interface TrackerKind {
    data class Countdown(val target: Moment, val style: CountdownStyle) : TrackerKind
    data class TimeSince(val start: Moment, val style: TimeSinceStyle) : TrackerKind
    data class Progress(val range: ProgressRange, val style: ProgressStyle) : TrackerKind
}

sealed interface ProgressRange {
    data object Year : ProgressRange
    data object Month : ProgressRange
    data object Week : ProgressRange

    /** [end] is inclusive: a date-only end lasts until the end of that day. */
    data class Custom(val start: Moment, val end: Moment) : ProgressRange
}

/**
 * [cameos]: cats may visit the card now and then (every style but the long cat).
 * [decorations]: the card dresses up for whatever occasion is on (see OccasionCalendar),
 * in the look the person picked ([decorationStyle]).
 */
data class Appearance(
    val theme: Theme = Theme.Tangerine,
    val cameos: Boolean = true,
    val decorations: Boolean = true,
    /** Which of the occasion's looks (Christmas: 0 snow, 1 lights). Out of range falls back to the first. */
    val decorationStyle: Int = 0,
) {
    companion object {
        val Default = Appearance()
    }
}

enum class Theme { Tangerine, Marigold, Sand, Paper, Stone, Cocoa, Clay, Peach, Lemon, Sage, Pine, Mint, Sky, Lavender, Lilac, Blush, Coral, Cranberry }
