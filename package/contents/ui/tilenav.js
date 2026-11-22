// SPDX-FileCopyrightText: 2026 Tessera contributors
// SPDX-License-Identifier: GPL-2.0-or-later
.pragma library

// Spatial keyboard navigation between tiles.
// rects: [{ id, x, y, w, h }] in any one coordinate space; dir: left|right|up|down.
// Returns the id of the nearest tile in that direction, or "" at the edge.
// Prefers tiles that overlap on the other axis, then the closest, then the one
// lined up with our start edge (so moving up from a wide tile lands on the first one).
function pick(from, rects, dir) {
    const eps = 0.5
    const horizontal = dir === "left" || dir === "right"
    let best = "", bestScore = Infinity, bestTie = Infinity
    for (const r of rects) {
        if (r.id === from.id) continue
        let gap
        if (dir === "right") gap = r.x - (from.x + from.w)
        else if (dir === "left") gap = from.x - (r.x + r.w)
        else if (dir === "down") gap = r.y - (from.y + from.h)
        else gap = from.y - (r.y + r.h)
        if (gap < -eps) continue
        const a0 = horizontal ? from.y : from.x, a1 = a0 + (horizontal ? from.h : from.w)
        const b0 = horizontal ? r.y : r.x, b1 = b0 + (horizontal ? r.h : r.w)
        const off = Math.max(0, b0 - a1 + eps, a0 - b1 + eps)
        const score = Math.max(0, gap) + off * 2
        const tie = Math.abs(b0 - a0)
        if (score < bestScore - 1e-6 || (Math.abs(score - bestScore) <= 1e-6 && tie < bestTie)) {
            best = r.id; bestScore = score; bestTie = tie
        }
    }
    return best
}
