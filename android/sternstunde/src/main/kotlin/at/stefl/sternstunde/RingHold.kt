package at.stefl.sternstunde

/** Another thing must be the better one for this time before its name comes. */
private const val CHANGE_S = 0.25

/** The ring must be empty for this time before the name goes away. */
private const val EMPTY_S = 0.6

/** After a drag of a strip, the ring takes no new thing for this time. */
private const val AFTER_DRAG_S = 0.8

/**
 * Keeps the thing in the ring calm: the rules of section 8 of
 * `design/2026-12-20-implementation.md`. Each update gives the time and what [pickInRing] found. It
 * has no clock and no sensors.
 *
 * While the dock is open or the app shows another time than now, the hold stays with its thing
 * ([following]). A thing that the user tapped is not a part of this class: it comes before [shown].
 */
class RingHold {
    /** The thing that has its name in the dock, or null. */
    var shown: Target? = null
        private set

    /** True while the dock stays with [shown], also if it is not in the ring. */
    var following = false
        private set

    private var open = false
    private var otherTime = false
    private var dragging = false
    private var quietUntil = Double.NEGATIVE_INFINITY

    /** What the ring has in place of [shown], and since when. */
    private var next: Target? = null
    private var since: Double? = null

    /**
     * A new observation at the time [t], in seconds. [picked] is the result of [pickInRing] with
     * [shown] as the current thing. [dragging] is true while the user changes the time or the date.
     */
    fun update(
        t: Double,
        picked: Target?,
        open: Boolean,
        otherTime: Boolean,
        dragging: Boolean,
    ) {
        val starts =
            (open && !this.open) || (otherTime && !this.otherTime) || (dragging && !this.dragging)
        this.open = open
        this.otherTime = otherTime
        this.dragging = dragging
        if (!open && !otherTime && !dragging) following = false
        else if (starts && shown != null) following = true
        if (dragging) quietUntil = t + AFTER_DRAG_S

        if (following || t < quietUntil || picked == shown) {
            since = null
            return
        }
        if (shown == null) {
            take(picked)
            return
        }
        val start = since
        if (start == null || picked != next) {
            next = picked
            since = t
        } else if (t - start >= if (picked == null) EMPTY_S else CHANGE_S) {
            take(picked)
        }
    }

    /** The cross: the thing goes away, and the ring is free until the next change of the time. */
    fun release() {
        following = false
        take(null)
    }

    private fun take(target: Target?) {
        shown = target
        since = null
    }
}
