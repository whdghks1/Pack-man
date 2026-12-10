import Foundation

enum Direction: Int, CaseIterable, Codable {
    case right, down, left, up
    var dx: Int { self == .right ? 1 : self == .left ? -1 : 0 }
    var dy: Int { self == .down ? 1 : self == .up ? -1 : 0 }
    var opposite: Direction { Direction(rawValue: (rawValue + 2) % 4)! }
}

struct Cell: Hashable, Codable {
    var x: Int
    var y: Int
    init(_ x: Int, _ y: Int) { self.x = x; self.y = y }
}

struct Ghost: Equatable {
    var cell: Cell
    var direction: Direction = .left
    var cooldown = 0
}

struct Game {
    static let layout = [
        "###############",
        "#o...........o#",
        "#.###.#.#.###.#",
        "#.....#.#.....#",
        "#.##.......##.#",
        "#....##.##....#",
        "###.........###",
        "....#.....#....",
        "#.#.#.###.#.#.#",
        "#.#.........#.#",
        "#...##...##...#",
        "#.##.......##.#",
        "#....#.#.#....#",
        "#o...........o#",
        "###############"
    ]
    static let size = 15
    static let playerStart = Cell(7, 13)
    static let ghostStarts = [Cell(6, 1), Cell(8, 1), Cell(3, 5), Cell(11, 5)]
    static let walls: Set<Cell> = {
        var result = Set<Cell>()
        for (y, row) in layout.enumerated() {
            for (x, symbol) in row.enumerated() where symbol == "#" {
                result.insert(Cell(x, y))
            }
        }
        return result
    }()
    static let initialPower: Set<Cell> = {
        var result = Set<Cell>()
        for (y, row) in layout.enumerated() {
            for (x, symbol) in row.enumerated() where symbol == "o" {
                result.insert(Cell(x, y))
            }
        }
        return result
    }()
    static let initialPellets: Set<Cell> = {
        var result = Set<Cell>()
        for (y, row) in layout.enumerated() {
            for (x, symbol) in row.enumerated() where symbol == "." {
                let cell = Cell(x, y)
                if cell != playerStart && !ghostStarts.contains(cell) { result.insert(cell) }
            }
        }
        return result
    }()

    var player = playerStart
    var direction: Direction = .left
    var requested: Direction = .left
    var ghosts = ghostStarts.map { Ghost(cell: $0) }
    var pellets = initialPellets
    var power = initialPower
    var score = 0
    var lives = 3
    var level = 1
    var tickCount = 0
    var powerTicks = 0
    var graceTicks = 0
    var ghostCombo = 0
    var running = false
    var isOver: Bool { lives <= 0 }

    static func next(_ cell: Cell, _ direction: Direction) -> Cell? {
        var x = cell.x + direction.dx
        let y = cell.y + direction.dy
        if y == 7 { x = (x + size) % size }
        let p = Cell(x, y)
        guard x >= 0, x < size, y >= 0, y < size, !walls.contains(p) else { return nil }
        return p
    }

    static func distances(from target: Cell) -> [Cell: Int] {
        var distance = [target: 0]
        var queue = [target]
        var index = 0
        while index < queue.count {
            let cell = queue[index]
            index += 1
            for direction in Direction.allCases {
                if let next = next(cell, direction), distance[next] == nil {
                    distance[next] = distance[cell]! + 1
                    queue.append(next)
                }
            }
        }
        return distance
    }

    mutating func steer(_ next: Direction) {
        guard !isOver else { return }
        requested = next
        running = true
    }

    mutating func pause() { running = false }

    mutating func resetActors() {
        player = Self.playerStart
        direction = .left
        requested = .left
        ghosts = Self.ghostStarts.map { Ghost(cell: $0) }
        tickCount = 0
        powerTicks = 0
        graceTicks = 0
        ghostCombo = 0
        running = false
    }

    mutating func collect() {
        if pellets.remove(player) != nil { score += 10 }
        if power.remove(player) != nil {
            score += 50
            powerTicks = 45
            ghostCombo = 0
            for i in ghosts.indices { ghosts[i].direction = ghosts[i].direction.opposite }
        }
    }

    // Returns true if a life was lost, so the current tick must stop.
    @discardableResult mutating func resolveCollisions() -> Bool {
        for i in ghosts.indices where ghosts[i].cell == player && ghosts[i].cooldown == 0 {
            if powerTicks > 0 {
                score += 200 * (1 << min(ghostCombo, 3))
                ghostCombo += 1
                ghosts[i] = Ghost(cell: Self.ghostStarts[i], cooldown: 14)
            } else if graceTicks == 0 {
                lives -= 1
                resetActors()
                graceTicks = 12
                return true
            }
        }
        return false
    }

    mutating func advanceIfCleared() -> Bool {
        guard pellets.isEmpty && power.isEmpty else { return false }
        level += 1
        pellets = Self.initialPellets
        power = Self.initialPower
        resetActors()
        return true
    }

    mutating func tick() {
        guard running && !isOver else { return }
        tickCount += 1
        if powerTicks > 0 { powerTicks -= 1 }
        if graceTicks > 0 { graceTicks -= 1 }
        for i in ghosts.indices where ghosts[i].cooldown > 0 { ghosts[i].cooldown -= 1 }

        if Self.next(player, requested) != nil { direction = requested }
        if let next = Self.next(player, direction) { player = next }
        collect()
        // Check before ghosts move, so actors cannot pass through each other.
        if resolveCollisions() { return }
        if advanceIfCleared() { return }

        let distance = Self.distances(from: player)
        for i in ghosts.indices {
            guard ghosts[i].cooldown == 0 else { continue }
            // Ghosts alternate turns and chase or wander at distinct cadences.
            let cadence = powerTicks > 0 ? 3 : 2
            guard (tickCount + i) % cadence == 0 else { continue }
            let ghost = ghosts[i]
            let options = Direction.allCases.compactMap { dir -> (Direction, Cell)? in
                guard let p = Self.next(ghost.cell, dir) else { return nil }
                return (dir, p)
            }
            let forward = options.filter { $0.0 != ghost.direction.opposite }
            let candidates = forward.isEmpty ? options : forward
            guard !candidates.isEmpty else { continue }
            let wander = powerTicks == 0 && (tickCount + i * 3) % (5 + i) == 0
            let choice: (Direction, Cell)?
            if wander {
                choice = candidates.randomElement()
            } else if powerTicks > 0 {
                choice = candidates.max { (distance[$0.1] ?? 0) < (distance[$1.1] ?? 0) }
            } else {
                choice = candidates.min { (distance[$0.1] ?? Int.max) < (distance[$1.1] ?? Int.max) }
            }
            if let choice = choice {
                ghosts[i].cell = choice.1
                ghosts[i].direction = choice.0
            }
        }
        _ = resolveCollisions()
    }
}
