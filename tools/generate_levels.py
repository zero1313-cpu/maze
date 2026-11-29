#!/usr/bin/env python3
"""Generate the twelve authored level resources (6 single + 6 dual).

Layouts are generated once from fixed seeds, validated for a start->goal route,
then written as Godot .tres resources. Re-running produces identical files.
"""
from __future__ import annotations

import collections
import os
import random

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "resources", "levels")
os.makedirs(OUT, exist_ok=True)

DIFFICULTIES = [
    ("Beginner", 0, 1, 0, 55.0, 85.0, 120.0),
    ("Easy", 1, 2, 0, 70.0, 105.0, 150.0),
    ("Medium", 2, 3, 1, 90.0, 130.0, 180.0),
    ("Hard", 3, 4, 1, 105.0, 150.0, 210.0),
    ("Expert", 4, 5, 2, 125.0, 175.0, 240.0),
    ("Extreme", 5, 6, 2, 145.0, 200.0, 270.0),
]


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
        nx, ny = rng.choice(options)
        grid[(y + ny) // 2][(x + nx) // 2] = "."
        grid[ny][nx] = "."
        stack.append((nx, ny))


def open_loops(grid, w, h, rng, amount):
    for y in range(2, h - 2):
        for x in range(2, w - 2):
            if grid[y][x] != "#":
                continue
            horizontal = grid[y][x - 1] == "." and grid[y][x + 1] == "."
            vertical = grid[y - 1][x] == "." and grid[y + 1][x] == "."
            if horizontal or vertical:
                if rng.random() < amount:
                    grid[y][x] = "."


def path_bfs(grid, start, goal, passable):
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
        for dx, dy in ((0, -1), (1, 0), (0, 1), (-1, 0)):
            nx, ny = x + dx, y + dy
            if (nx, ny) in prev:
                continue
            if 0 <= nx < len(grid[0]) and 0 <= ny < len(grid) and grid[ny][nx] in passable:
                prev[(nx, ny)] = cur
                q.append((nx, ny))
    return []


def build_map(w, h, seed, difficulty, hole_count, obstacle_count, loop_amount):
    rng = random.Random(seed)
    grid = [["#" for _ in range(w)] for _ in range(h)]
    carve(grid, w, h, rng)
    open_loops(grid, w, h, rng, loop_amount)

    start = (1, 1)
    goal = (w // 2, h // 2)
    grid[goal[1]][goal[0]] = "."
    # Make sure the centre connects to the maze.
    if not path_bfs(grid, start, goal, ".,SMOT"):
        for dx, dy in ((0, -1), (1, 0), (0, 1), (-1, 0)):
            nx, ny = goal[0] + dx, goal[1] + dy
            if 0 < nx < w - 1 and 0 < ny < h - 1:
                grid[ny][nx] = "."
                if path_bfs(grid, start, goal, ".,SMOT"):
                    break

    route = path_bfs(grid, start, goal, ".,SMOT")
    assert route, f"Unreachable goal (seed {seed})"
    on_route = set(route)

    # Penalty holes go only in true dead ends, never on the solution route.
    dead_ends = []
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if grid[y][x] != "." or (x, y) in on_route or (x, y) in (start, goal):
                continue
            count = sum(grid[y + dy][x + dx] == "." for dx, dy in ((0, -1), (1, 0), (0, 1), (-1, 0)))
            if count == 1:
                dead_ends.append((x, y))
    rng.shuffle(dead_ends)
    for x, y in dead_ends[:hole_count]:
        grid[y][x] = "O"

    # Sliding blocks sit on the route but leave a one-cell bypass when possible.
    mid = route[len(route) // 4: (3 * len(route)) // 4]
    mid = [p for p in mid if p not in (start, goal)]
    rng.shuffle(mid)
    placed = 0
    for x, y in mid:
        if placed >= obstacle_count:
            break
        if any(grid[y + dy][x + dx] == "M" for dx, dy in ((0, -1), (1, 0), (0, 1), (-1, 0))):
            continue
        grid[y][x] = "M"
        placed += 1

    grid[start[1]][start[0]] = "S"
    grid[goal[1]][goal[0]] = "T"

    # Final validation with holes blocked.
    assert path_bfs(grid, start, goal, ".,SMT"), f"Holes block route (seed {seed})"
    return ["".join(row) for row in grid]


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
three_star_time = {three}
two_star_time = {two}
par_time = {par}
'''


def main():
    for i, (name, diff, holes, obstacles, three, two, par) in enumerate(DIFFICULTIES):
        single = build_map(13, 11, 1000 + i, diff, holes, obstacles, 0.03 + diff * 0.04)
        dual_a = build_map(9, 11, 2000 + i, diff, holes, max(0, obstacles - 1), 0.02 + diff * 0.035)
        dual_b = build_map(9, 11, 3000 + i, diff, holes, max(0, obstacles - 1), 0.02 + diff * 0.035)
        desc = [
            "Wide corridors. Learn how tilt affects the marble.",
            "A few turns and your first penalty holes.",
            "Narrow passages and a sliding wooden block.",
            "Long detours and several false routes.",
            "Tight corners, two moving blocks and many holes.",
            "A brutal test of patience and precision.",
        ][i]
        with open(os.path.join(OUT, f"single_{i}.tres"), "w") as f:
            f.write(tres_string(name, desc, diff, single, dual_a, dual_b, three, two, par))
        with open(os.path.join(OUT, f"dual_{i}.tres"), "w") as f:
            f.write(tres_string(name + " · Dual", desc, diff, single, dual_a, dual_b,
                                three * 1.35, two * 1.35, par * 1.35))
        print(f"level {i}: {name}  route={len(''.join(single))} chars")


if __name__ == "__main__":
    main()
