#!/usr/bin/env python3
"""Generate the twelve authored level resources (6 single + 6 dual).

Layouts are generated from fixed seeds, screened for route length, branching,
dead ends and dual-board divergence, validated for a start->goal route, then
written as Godot .tres resources. Re-running produces identical files.
"""
from __future__ import annotations

import collections
import os
import random

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "resources", "levels")
os.makedirs(OUT, exist_ok=True)

# name, difficulty, single holes/movers, dual holes/movers, route/intersection
# minimums for single boards and the required route-length gap between boards.
DIFFICULTIES = [
    # name, diff, holes, movers, dual holes, dual movers, single route min,
    # single junction min, single dead-end min, dual route gap min,
    # dual route min, dual junction min, dual dead-end min
    ("Beginner", 0, 2, 0, 1, 0, 30, 8, 4, 5, 22, 6, 4),
    ("Easy", 1, 3, 0, 2, 0, 38, 8, 4, 6, 28, 7, 4),
    ("Medium", 2, 5, 1, 3, 1, 42, 8, 5, 6, 32, 8, 5),
    ("Hard", 3, 7, 1, 4, 1, 46, 8, 5, 7, 36, 8, 5),
    ("Expert", 4, 9, 2, 5, 2, 46, 9, 4, 7, 38, 9, 6),
    ("Extreme", 5, 11, 3, 6, 2, 48, 6, 4, 8, 40, 9, 6),
]

DESCRIPTIONS = [
    "Longer turns and false starts. Learn to read the whole board.",
    "Branching corridors and your first penalty holes.",
    "Tight junctions, a sliding block and tempting dead ends.",
    "Long detours, several misleading routes and moving hazards.",
    "Tight corners, two moving blocks and a field of penalty holes.",
    "A brutal test of patience, precision and route memory.",
]

OPEN = set(".,SMT")
DIRECTIONS = ((0, -1), (1, 0), (0, 1), (-1, 0))


def neighbours(x, y, w, h):
    for dx, dy in ((0, -2), (2, 0), (0, 2), (-2, 0)):
        nx, ny = x + dx, y + dy
        if 0 < nx < w - 1 and 0 < ny < h - 1:
            yield nx, ny


def carve(grid, w, h, rng):
    stack = [(1, 1)]
    grid[1][1] = "."
    while stack:
        x, y = stack[-1]
        options = [(nx, ny) for nx, ny in neighbours(x, y, w, h) if grid[ny][nx] == "#"]
        if not options:
            stack.pop()
            continue
        # Bias away from the newest cell's parent so routes meander instead of
        # forming a long straight trunk.
        nx, ny = rng.choice(options)
        grid[(y + ny) // 2][(x + nx) // 2] = "."
        grid[ny][nx] = "."
        stack.append((nx, ny))


def open_loops(grid, w, h, rng, amount):
    for y in range(2, h - 2):
        for x in range(2, w - 2):
            if grid[y][x] != "#":
                continue
            horizontal = grid[y][x - 1] in OPEN and grid[y][x + 1] in OPEN
            vertical = grid[y - 1][x] in OPEN and grid[y + 1][x] in OPEN
            if (horizontal or vertical) and rng.random() < amount:
                grid[y][x] = "."


def path_bfs(grid, start, goal):
    q = collections.deque([start])
    prev = {start: None}
    while q:
        cur = q.popleft()
        if cur == goal:
            out = []
            while cur is not None:
                out.append(cur)
                cur = prev[cur]
            return out
        x, y = cur
        for dx, dy in DIRECTIONS:
            nx, ny = x + dx, y + dy
            if (nx, ny) in prev:
                continue
            if 0 <= nx < len(grid[0]) and 0 <= ny < len(grid) and grid[ny][nx] in OPEN:
                prev[(nx, ny)] = cur
                q.append((nx, ny))
    return []


def degree(grid, x, y):
    return sum(
        0 <= x + dx < len(grid[0]) and 0 <= y + dy < len(grid) and grid[y + dy][x + dx] in OPEN
        for dx, dy in DIRECTIONS
    )


def analyse(grid, start, goal):
    route = path_bfs(grid, start, goal)
    intersections = 0
    dead_ends = 0
    for y in range(1, len(grid) - 1):
        for x in range(1, len(grid[0]) - 1):
            if grid[y][x] not in OPEN:
                continue
            deg = degree(grid, x, y)
            intersections += deg >= 3
            dead_ends += deg == 1
    turns = 0
    for i in range(2, len(route)):
        a = (route[i - 1][0] - route[i - 2][0], route[i - 1][1] - route[i - 2][1])
        b = (route[i][0] - route[i - 1][0], route[i][1] - route[i - 1][1])
        turns += a != b
    return {
        "route": route,
        "route_len": len(route),
        "intersections": intersections,
        "dead_ends": dead_ends,
        "turns": turns,
        "holes": sum(row.count("O") for row in grid),
        "movers": sum(row.count("M") for row in grid),
    }


def build_map(w, h, seed, holes, movers, loop_amount, min_route, min_intersections,
              min_dead_ends, attempts=1500):
    start = (1, 1)
    goal = (w - 2, h - 2)
    for attempt in range(attempts):
        rng = random.Random(seed + attempt * 7919)
        grid = [["#" for _ in range(w)] for _ in range(h)]
        carve(grid, w, h, rng)
        open_loops(grid, w, h, rng, loop_amount)
        grid[start[1]][start[0]] = "."
        grid[goal[1]][goal[0]] = "."

        stats = analyse(grid, start, goal)
        if (stats["route_len"] < min_route
                or stats["intersections"] < min_intersections
                or stats["dead_ends"] < min_dead_ends):
            continue

        route = set(stats["route"])
        reserved = {start, goal}
        for x, y in route:
            if x in (start[0], goal[0]) and y in (start[1], goal[1]):
                reserved.add((x, y))
        # Prefer true dead ends for penalty holes; fall back to off-route
        # junctions only when a small board does not have enough of them.
        candidates = []
        for y in range(1, h - 1):
            for x in range(1, w - 1):
                if grid[y][x] != "." or (x, y) in route or (x, y) in reserved:
                    continue
                candidates.append(((x, y), degree(grid, x, y)))
        candidates.sort(key=lambda item: item[1])
        for (x, y), _ in candidates[:holes]:
            grid[y][x] = "O"

        placed = 0
        mid = [p for p in stats["route"] if p not in (start, goal)]
        lo, hi = len(mid) // 4, (3 * len(mid)) // 4
        mid = mid[lo:hi]
        rng.shuffle(mid)
        for x, y in mid:
            if placed >= movers or grid[y][x] != ".":
                continue
            grid[y][x] = "M"
            placed += 1

        grid[start[1]][start[0]] = "S"
        grid[goal[1]][goal[0]] = "T"
        final_stats = analyse(grid, start, goal)
        if (final_stats["route"]
                and final_stats["route_len"] >= min_route
                and final_stats["intersections"] >= min_intersections
                and final_stats["dead_ends"] >= min_dead_ends
                and final_stats["holes"] == holes
                and final_stats["movers"] >= movers):
            return ["".join(row) for row in grid], final_stats
    raise RuntimeError(
        f"No qualifying map for {w}x{h} seed {seed} (route>={min_route})"
    )


def build_pair(w, h, seed_a, seed_b, holes, movers, loop_a, loop_b,
               min_route, min_intersections, min_dead_ends, min_gap):
    for attempt in range(400):
        try:
            a, stats_a = build_map(w, h, seed_a + attempt * 15485863, holes, movers,
                                   loop_a, min_route, min_intersections, min_dead_ends)
            b, stats_b = build_map(w, h, seed_b + attempt * 104729, holes, movers,
                                   loop_b, min_route, min_intersections, min_dead_ends)
        except RuntimeError:
            continue
        if (a != b and abs(stats_a["route_len"] - stats_b["route_len"]) >= min_gap
                and stats_a["turns"] != stats_b["turns"]):
            return a, stats_a, b, stats_b
    raise RuntimeError(f"No sufficiently different dual pair for seeds {seed_a}/{seed_b}")


def tres_string(name, desc, diff, single, dual_a, dual_b, three, two, par):
    def arr(lines):
        return "PackedStringArray(" + ", ".join('"%s"' % line for line in lines) + ")"
    return f'''[gd_resource type="Resource" script_class="LevelData" load_steps=2 format=3]

[ext_resource type="Script" path="res://scripts/level_data.gd" id="1_data"]

[resource]
script = ExtResource("1_data")
display_name = "{name}"
description = "{desc}"
difficulty = {diff}
single_map = {arr(single)}
dual_map_a = {arr(dual_a)}
dual_map_b = {arr(dual_b)}
three_star_time = {three:.2f}
two_star_time = {two:.2f}
par_time = {par:.2f}
'''


def main():
    for i, (name, diff, holes, movers, d_holes, d_movers,
            min_route, min_intersections, min_dead_ends, min_gap,
            dual_route, dual_intersections, dual_dead_ends) in enumerate(DIFFICULTIES):
        single, stats = build_map(
            15, 11, 1100 + i * 37, holes, movers,
            0.02 + diff * 0.005, min_route, min_intersections, min_dead_ends)
        dual_a, stats_a, dual_b, stats_b = build_pair(
            13, 11, 2100 + i * 41, 3100 + i * 53, d_holes, d_movers,
            0.09 + diff * 0.010, 0.012 + diff * 0.006,
            dual_route, dual_intersections, dual_dead_ends, min_gap)

        single_three = max(45.0, round(stats["route_len"] * 1.85, 2))
        dual_three = max(55.0, round(max(stats_a["route_len"], stats_b["route_len"]) * 2.15, 2))
        with open(os.path.join(OUT, f"single_{i}.tres"), "w") as f:
            f.write(tres_string(name, DESCRIPTIONS[i], diff, single,
                                dual_a, dual_b, single_three,
                                round(single_three * 1.45, 2),
                                round(single_three * 1.9, 2)))
        with open(os.path.join(OUT, f"dual_{i}.tres"), "w") as f:
            f.write(tres_string(name + " · Dual", DESCRIPTIONS[i], diff, single,
                                dual_a, dual_b, dual_three,
                                round(dual_three * 1.4, 2),
                                round(dual_three * 1.8, 2)))
        print(
            f"level {i}: {name:9s} single route={stats['route_len']:2d} "
            f"junctions={stats['intersections']:2d} dead={stats['dead_ends']:2d} "
            f"turns={stats['turns']:2d} holes={stats['holes']:2d} movers={stats['movers']} | "
            f"dual A/B route={stats_a['route_len']:2d}/{stats_b['route_len']:2d} "
            f"junctions={stats_a['intersections']:2d}/{stats_b['intersections']:2d}"
        )


if __name__ == "__main__":
    main()
