import Foundation

func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    guard condition() else { fatalError(name) }
    print("PASS: \(name)")
}

check(Game.layout.count == 15 && Game.layout.allSatisfy { $0.count == 15 }, "maze dimensions")
check(Game.distances(from: Game.playerStart).count == 225 - Game.walls.count, "all corridors reachable")
check(Game.ghostStarts.allSatisfy { !Game.walls.contains($0) }, "ghost spawn points")
check(Game.initialPower.count == 4, "four power pellets")
check(Game.next(Cell(0, 7), .left) == Cell(14, 7), "left tunnel")
check(Game.next(Cell(14, 7), .right) == Cell(0, 7), "right tunnel")
check(Game.next(Cell(1, 1), .up) == nil, "wall blocks movement")
var g = Game()
check(g.lives == 3 && g.ghosts.count == 4 && !g.running, "initial state")
let initial = g.player
g.tick()
check(g.player == initial && g.tickCount == 0, "paused tick is inert")
g.steer(.left); g.tick()
check(g.player == Cell(6, 13) && g.score == 10, "move and eat pellet")
g.pause()
let frozen = g.player
g.tick()
check(g.player == frozen, "pause stops player")
g = Game()
g.player = Cell(1, 1)
g.collect()
check(g.powerTicks == 45 && g.score == 50 && !g.power.contains(g.player), "power pellet")
g.ghosts[0].cell = g.player
check(!g.resolveCollisions() && g.score == 250 && g.lives == 3 && g.ghosts[0].cooldown > 0, "eat frightened ghost")
g.ghosts[1].cell = g.player
check(!g.resolveCollisions() && g.score == 650, "ghost combo")
g = Game()
g.ghosts[0].cell = g.player
check(g.resolveCollisions() && g.lives == 2 && !g.running, "normal collision loses life")
check(g.player == Game.playerStart && g.ghosts[0].cell == Game.ghostStarts[0], "respawn positions")
g.ghosts[0].cell = g.player
check(!g.resolveCollisions() && g.lives == 2, "respawn grace")
g.graceTicks = 0; g.lives = 1
check(g.resolveCollisions() && g.isOver, "last life ends game")
g.steer(.left)
check(!g.running, "game over cannot resume")
g = Game(); g.score = 1200; g.lives = 2
g.pellets.removeAll(); g.power.removeAll()
check(g.advanceIfCleared() && g.level == 2 && g.score == 1200 && g.lives == 2, "stage clear keeps score and lives")
check(g.pellets == Game.initialPellets && g.power == Game.initialPower && !g.running, "stage reset awaits input")
g = Game()
for _ in 0..<1000 {
    if g.isOver { g = Game() }
    g.steer(Direction.allCases.randomElement()!)
    g.tick()
    precondition(!Game.walls.contains(g.player) && g.ghosts.allSatisfy { !Game.walls.contains($0.cell) }, "actors remain on paths")
}

print("PASS: 1000 random ticks")
