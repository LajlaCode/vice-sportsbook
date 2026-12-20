--!strict
-- Vice Sportsbook — a betting app drawn on the GTA VI story-mode phone.
-- Built on VISE 0.9.x (Luau). Six sports, all fictional: leagues, teams,
-- players, horses and logos are original. In-game money only.
--
--   Football        Leonida League            1X2 · Goals 2.5
--   Am. football    Leonida Gridiron League   Moneyline · Spread · Total
--   Basketball      Leonida Hoops League      Moneyline · Spread · Total
--   Tennis          Leonida Open              Winner · First set · Sets
--   Horse racing    Vice City Downs           Win · Top 3
--   Cricket         Leonida Premier T20       Winner · 1st innings runs
--
-- Every sport runs non-stop, with its own schedule. Odds come from running
-- each match many times in the background; the match itself is one more,
-- separate run, fixed by the season's seed. Stakes come out of your BuckMe
-- bank and winnings are paid back into it.
--
-- The season seed, the league clock, bets and totals are stored in your
-- story save, so loading an older save rewinds the sportsbook along with
-- your money.
--
-- Controls (phone app):
--   Up / Down        move              Left / Right   pick odds / change a value / sport
--   Enter / A        select            Backspace / Ctrl / B  back / close
--   Q / E, LB / RB   Matches, My bets and History tabs
--   F7               open or close the app while the phone is out

local GameUI = require("game_ui")

local VERSION = "2.1.2"
local SAVE_NAME = "Vice Sportsbook"
local WALLET = 0x545AA73A -- PATHSET_PLAYER_CURRENCY_BANK (BuckMe; stakes and winnings)

local UPCOMING = 6 -- matches open for betting per sport
local MAX_OPEN = 10 -- open bets at once
local KEEP_SETTLED = 50 -- settled bets kept for the History tab
local MARGIN = 1.06 -- bookmaker margin
local SAMPLES = 300 -- background runs per match for the odds
local STAKES = { 100, 250, 500, 1000, 2500, 5000, 10000 }

type Side = { name: string, short: string, code: string, rating: number, cell: { number }? }

-- atlas cells: football crests sit in the left half, everything else in the right
local function left_cell(i: number): { number }
    return { ((i - 1) % 8) * 128 + 4, 400 + ((i - 1) // 8) * 128 + 4 }
end
local function right_cell(i: number): { number }
    return { 1024 + (i % 8) * 128 + 4, (i // 8) * 128 + 4 }
end

local FOOTBALL: { Side } = {
    { name = "Vice City Flamingos", short = "Flamingos", code = "VCF", rating = 84 },
    { name = "Vice Beach Sharks", short = "Sharks", code = "VBS", rating = 80 },
    { name = "Grassrivers Gators", short = "Gators", code = "GRG", rating = 76 },
    { name = "Port Gellhorn Pelicans", short = "Pelicans", code = "PGP", rating = 72 },
    { name = "Leonida Keys Barracudas", short = "Barracudas", code = "LKB", rating = 70 },
    { name = "Coral Bay Cobras", short = "Cobras", code = "CBC", rating = 69 },
    { name = "Palm Coast Panthers", short = "Panthers", code = "PCP", rating = 67 },
    { name = "Mount Kalaga Bears", short = "Bears", code = "MKB", rating = 66 },
    { name = "Sunset Reef Rays", short = "Rays", code = "SRR", rating = 64 },
    { name = "Ambrosia Hornets", short = "Hornets", code = "AMH", rating = 62 },
    { name = "Starfish Isle Mariners", short = "Mariners", code = "SIM", rating = 60 },
    { name = "Swamp Ridge Herons", short = "Herons", code = "SRH", rating = 58 },
}
local GRIDIRON: { Side } = {
    { name = "Vice City Vipers", short = "Vipers", code = "VCV", rating = 84 },
    { name = "Leonida Storm", short = "Storm", code = "LST", rating = 80 },
    { name = "Kalaga Kodiaks", short = "Kodiaks", code = "KAL", rating = 76 },
    { name = "Ambrosia Aces", short = "Aces", code = "AMB", rating = 73 },
    { name = "Keys Krakens", short = "Krakens", code = "KEY", rating = 70 },
    { name = "Palm Coast Pumas", short = "Pumas", code = "PCP", rating = 67 },
    { name = "Sunset Surge", short = "Surge", code = "SUN", rating = 64 },
    { name = "Swamp Ridge Raptors", short = "Raptors", code = "SRR", rating = 61 },
}
local HOOPS: { Side } = {
    { name = "Vice City Neon", short = "Neon", code = "VCN", rating = 85 },
    { name = "Ocean Drive Waves", short = "Waves", code = "ODW", rating = 81 },
    { name = "Gellhorn Gulls", short = "Gulls", code = "GEL", rating = 77 },
    { name = "Kalaga Summit", short = "Summit", code = "KAL", rating = 74 },
    { name = "Keys Tides", short = "Tides", code = "KEY", rating = 71 },
    { name = "Ambrosia Comets", short = "Comets", code = "AMB", rating = 68 },
    { name = "Grassrivers Rattlers", short = "Rattlers", code = "GRR", rating = 65 },
    { name = "Palm Coast Flyers", short = "Flyers", code = "PCF", rating = 62 },
}
local TENNIS: { Side } = {
    { name = "Marco Vellani", short = "Vellani", code = "VEL", rating = 86 },
    { name = "Jace Holloway", short = "Holloway", code = "HOL", rating = 83 },
    { name = "Rafa Dominguez", short = "Dominguez", code = "DOM", rating = 81 },
    { name = "Tomas Kerr", short = "Kerr", code = "KER", rating = 78 },
    { name = "Luca Brandt", short = "Brandt", code = "BRA", rating = 76 },
    { name = "Andre Silva", short = "Silva", code = "SIL", rating = 74 },
    { name = "Kenji Mori", short = "Mori", code = "MOR", rating = 72 },
    { name = "Oliver Hart", short = "Hart", code = "HAR", rating = 70 },
    { name = "Nikolai Petrov", short = "Petrov", code = "PET", rating = 68 },
    { name = "Sam Okafor", short = "Okafor", code = "OKA", rating = 66 },
    { name = "Diego Ruiz", short = "Ruiz", code = "RUI", rating = 64 },
    { name = "Felix Lund", short = "Lund", code = "LUN", rating = 62 },
}
local HORSES: { Side } = {
    { name = "Neon Mirage", short = "Neon Mirage", code = "NEO", rating = 84 },
    { name = "Vice Velvet", short = "Vice Velvet", code = "VEL", rating = 82 },
    { name = "Lucky Gator", short = "Lucky Gator", code = "LUC", rating = 80 },
    { name = "Midnight Ocean", short = "Midnight Ocean", code = "MID", rating = 78 },
    { name = "Palm Thunder", short = "Palm Thunder", code = "PAL", rating = 77 },
    { name = "Keys Comet", short = "Keys Comet", code = "KEY", rating = 75 },
    { name = "Golden Swamp", short = "Golden Swamp", code = "GOL", rating = 74 },
    { name = "Sunset Rocket", short = "Sunset Rocket", code = "SUN", rating = 72 },
    { name = "Flamingo Dash", short = "Flamingo Dash", code = "FLA", rating = 70 },
    { name = "Storm Ranger", short = "Storm Ranger", code = "STO", rating = 68 },
}
local CRICKET: { Side } = {
    { name = "Vice City Strikers", short = "Strikers", code = "VCS", rating = 84 },
    { name = "Port Gellhorn Royals", short = "Royals", code = "PGR", rating = 80 },
    { name = "Kalaga Kings", short = "Kings", code = "KAL", rating = 77 },
    { name = "Grassrivers Titans", short = "Titans", code = "GRT", rating = 74 },
    { name = "Keys Chargers", short = "Chargers", code = "KEY", rating = 71 },
    { name = "Ambrosia Blasters", short = "Blasters", code = "AMB", rating = 68 },
    { name = "Palm Coast Thunder", short = "Thunder", code = "PCT", rating = 65 },
    { name = "Sunset Warriors", short = "Warriors", code = "SUW", rating = 62 },
}

for i, t in FOOTBALL do
    t.cell = left_cell(i)
end
local next_cell = 0
for _, group in { GRIDIRON, HOOPS, TENNIS, HORSES, CRICKET } do
    for _, t in group do
        t.cell = right_cell(next_cell)
        next_cell += 1
    end
end

-- ---------------------------------------------------------------- helpers --

local function log(msg: string)
    vise.log("[Sportsbook] " .. msg)
end

local function money(n: number): string
    local s = tostring(math.floor(math.abs(n)))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then
        out = out:sub(2)
    end
    return (if n < 0 then "-$" else "$") .. out
end

local function odds_text(x100: number): string
    return string.format("%.2f", x100 / 100)
end

local function clock_text(seconds: number): string
    local s = math.max(0, math.floor(seconds))
    return string.format("%d:%02d", s // 60, s % 60)
end

-- Park-Miller generator: products stay below 2^53, so it is exact in Luau.
local function make_rng(seed: number): () -> number
    local s = (math.floor(seed) % 2147483646) + 1
    return function(): number
        s = (s * 48271) % 2147483647
        return (s - 1) / 2147483646
    end
end

local function poisson_draw(r: () -> number, lambda: number): number
    local limit, k, p = math.exp(-lambda), 0, 1.0
    repeat
        k += 1
        p *= r()
    until p <= limit or k > 12
    return k - 1
end

local function poisson_pmf(lambda: number, k: number): number
    local f = 1
    for i = 2, k do
        f *= i
    end
    return math.exp(-lambda) * lambda ^ k / f
end

local function price(p: number): number
    -- decimal odds x100 with margin, between 1.05 and 25.00
    return math.clamp(math.floor(100 / (p * MARGIN) + 0.5), 105, 2500)
end

-- ------------------------------------------------------------------ state --

type Bet = {
    id: number,
    sport: number,
    match: number,
    market: number,
    pick: number,
    stake: number,
    odds: number, -- x100
    state: number, -- 0 open, 1 won, 2 lost
    payout: number,
}

local state = {
    loaded = false,
    seed = 0,
    t = 0.0, -- league clock, seconds of play
    next_id = 1,
    pending = 0, -- winnings that could not be paid yet
    wagered = 0,
    returned = 0,
    bets = {} :: { Bet },
}

local save_gen = -1
local dirty = false
local save_timer = 0.0

local function encode(): string
    local parts = {
        string.format("VSB3;%d;%d;%d;%d;%d;%d", state.seed, math.floor(state.t), state.next_id,
            state.pending, state.wagered, state.returned),
    }
    for _, b in state.bets do
        table.insert(parts, string.format("%d,%d,%d,%d,%d,%d,%d,%d,%d",
            b.id, b.sport, b.match, b.market, b.pick, b.stake, b.odds, b.state, b.payout))
    end
    return table.concat(parts, "|")
end

local function fresh()
    state.seed = math.floor(vise.time.now() % 2000000000) + math.random(1, 100000)
    state.t = 0.0
    state.next_id = 1
    state.pending = 0
    state.wagered = 0
    state.returned = 0
    state.bets = {}
end

local function decode(s: string?)
    fresh()
    if s == nil then
        return
    end
    local records = string.split(s, "|")
    local head = string.split(records[1] or "", ";")
    local v = head[1]
    if (v ~= "VSB1" and v ~= "VSB2" and v ~= "VSB3") or #head < 7 then
        log("unknown save data; starting a new season")
        return
    end
    state.seed = tonumber(head[2]) or state.seed
    state.t = tonumber(head[3]) or 0
    state.next_id = tonumber(head[4]) or 1
    state.pending = tonumber(head[5]) or 0
    state.wagered = tonumber(head[6]) or 0
    state.returned = tonumber(head[7]) or 0
    local legacy = v ~= "VSB3" -- 1.x and 2.0 ran their own clock: their matches no longer exist
    for i = 2, #records do
        local f = string.split(records[i], ",")
        local n: { number } = {}
        for j = 1, #f do
            n[j] = tonumber(f[j]) or 0
        end
        local b: Bet? = nil
        if v == "VSB1" and #n == 8 then
            b = { id = n[1], sport = 1, match = n[2], market = n[3], pick = n[4],
                stake = n[5], odds = n[6], state = n[7], payout = n[8] }
        elseif #n == 9 then
            b = { id = n[1], sport = n[2], match = n[3], market = n[4], pick = n[5],
                stake = n[6], odds = n[7], state = n[8], payout = n[9] }
        end
        if b ~= nil then
            if not legacy then
                table.insert(state.bets, b)
            elseif b.state == 0 then -- refund open bets from the old schedule
                state.pending += b.stake
                state.wagered = math.max(0, state.wagered - b.stake)
            end
        end
    end
    if legacy then
        state.t = 0
        log("moved to the game-calendar schedule: open bets refunded, old history cleared")
    end
end

local function persist()
    if not state.loaded or type(vise.gameui) ~= "table" then
        return
    end
    local ok = vise.gameui.save_set(SAVE_NAME, save_gen, encode())
    if ok then
        dirty = false
    end
end

-- ----------------------------------------------------------------- sports --

type Market = {
    name: string,
    labels: { string },
    odds: { number }, -- x100
    wins: (res: any, pick: number) -> boolean,
}

type Match = {
    sport: number,
    k: number,
    kickoff: number,
    home: Side,
    away: Side,
    field: { Side }?, -- races: the runners
    res: any,
    markets: { Market },
}

type Sport = {
    id: string,
    name: string,
    league: string,
    duration: number, -- game minutes from start to finish
    fixtures: (d: number, wd: number, r: () -> number) -> { number }, -- start times (minute of the day)
    race: boolean,
    icon: { number }, -- atlas cell
    build: (m: Match, r: () -> number, mc: () -> number) -> (),
    live: (m: Match, f: number) -> (string, string, string), -- home score, away score, status
    final: (m: Match) -> string,
}

type Sim = (r: () -> number) -> any

local function normal(r: () -> number): number
    return (r() + r() + r() + r() - 2) * 1.732
end

local function pick_two(r: () -> number, n: number): (number, number)
    local a = math.floor(r() * n) + 1
    local b = math.floor(r() * (n - 1)) + 1
    if b >= a then
        b += 1
    end
    return a, b
end

local function overs_text(o: number): string
    local whole = math.floor(o)
    return string.format("%d.%d", whole, math.floor((o - whole) * 6))
end

local function mmss(minutes: number): string
    local s = math.max(0, math.floor(minutes * 60))
    return string.format("%02d:%02d", s // 60, s % 60)
end

local function line_text(l: number): string
    return string.format("%.1f", l)
end

-- Odds for the markets from background runs (`samples` are results of `sim`).
local function market_odds(samples: { any }, wins: (res: any, pick: number) -> boolean, picks: number): { number }
    local odds = {}
    for p = 1, picks do
        local n = 0
        for _, res in samples do
            if wins(res, p) then
                n += 1
            end
        end
        odds[p] = price(math.clamp(n / #samples, 0.03, 0.97))
    end
    return odds
end

local function median(list: { number }): number
    table.sort(list)
    return list[math.max(1, #list // 2)]
end

-- Moneyline, spread and total for two-sided points sports (res.h, res.a).
local function points_markets(m: Match, samples: { any }, total_name: string): { Market }
    local margins, totals = {}, {}
    for i, s in samples do
        margins[i] = s.h - s.a
        totals[i] = s.h + s.a
    end
    local med = median(margins)
    local spread = math.floor(math.abs(med)) + 0.5
    local home_line = if med >= 0 then -spread else spread
    local total = math.floor(median(totals)) + 0.5
    local function ml(res: any, p: number): boolean
        return (res.h > res.a) == (p == 1)
    end
    local function sp(res: any, p: number): boolean
        return (res.h - res.a + home_line > 0) == (p == 1)
    end
    local function tot(res: any, p: number): boolean
        return (res.h + res.a > total) == (p == 1)
    end
    local function signed(v: number): string
        return (if v > 0 then "+" else "") .. line_text(v)
    end
    return {
        { name = "Moneyline", labels = { m.home.short, m.away.short }, odds = market_odds(samples, ml, 2), wins = ml },
        {
            name = "Spread",
            labels = { m.home.short .. " " .. signed(home_line), m.away.short .. " " .. signed(-home_line) },
            odds = market_odds(samples, sp, 2),
            wins = sp,
        },
        {
            name = total_name,
            labels = { "Over " .. line_text(total), "Under " .. line_text(total) },
            odds = market_odds(samples, tot, 2),
            wins = tot,
        },
    }
end

local function run(n: number, sim: Sim, mc: () -> number): { any }
    local out = {}
    for i = 1, n do
        out[i] = sim(mc)
    end
    return out
end

-- Football ----------------------------------------------------------------
-- (kept exactly as in 1.x so bets from older saves settle the same way)

local function football_score(m: Match, upto: number): (number, number)
    local h, a = 0, 0
    for _, g in m.res.goals do
        if g.minute <= upto then
            if g.home then
                h += 1
            else
                a += 1
            end
        end
    end
    return h, a
end

local SPORTS: { Sport } = {}

SPORTS[1] = {
    id = "football", name = "Football", league = "Leonida League",
    duration = 105, race = false, icon = { 4, 660 },
    fixtures = function(_d: number, wd: number, r: () -> number): { number }
        -- US soccer slots: Saturday afternoon and evening, Sunday evening, some Wednesdays
        if wd == 6 then
            return table.move({ 870, 1170, 1290 }, 1, 2 + math.floor(r() * 2), 1, {})
        elseif wd == 0 then
            return table.move({ 1020, 1140 }, 1, 1 + math.floor(r() * 2), 1, {})
        elseif wd == 3 and r() < 0.6 then
            return { 1170 }
        end
        return {}
    end,
    build = function(m: Match, r: () -> number, _mc: () -> number)
        local a, b = pick_two(r, #FOOTBALL)
        local home, away = FOOTBALL[a], FOOTBALL[b]
        m.home, m.away = home, away
        local diff = (home.rating - away.rating) / 40
        local lh = 1.45 * math.exp(diff) + 0.10
        local la = 1.20 * math.exp(-diff)
        local ph, pd, pa = 0.0, 0.0, 0.0
        for i = 0, 10 do
            for j = 0, 10 do
                local p = poisson_pmf(lh, i) * poisson_pmf(la, j)
                if i > j then
                    ph += p
                elseif i == j then
                    pd += p
                else
                    pa += p
                end
            end
        end
        local under = 0.0
        for n = 0, 2 do
            under += poisson_pmf(lh + la, n)
        end
        local goals = {}
        for _ = 1, poisson_draw(r, lh) do
            table.insert(goals, { minute = math.floor(r() * 90) + 1, home = true })
        end
        for _ = 1, poisson_draw(r, la) do
            table.insert(goals, { minute = math.floor(r() * 90) + 1, home = false })
        end
        table.sort(goals, function(x, y)
            return x.minute < y.minute
        end)
        local h, aw = 0, 0
        for _, g in goals do
            if g.home then
                h += 1
            else
                aw += 1
            end
        end
        m.res = { goals = goals, h = h, a = aw }
        m.markets = {
            {
                name = "Match result",
                labels = { home.short, "Draw", away.short },
                odds = { price(ph), price(pd), price(pa) },
                wins = function(res: any, p: number): boolean
                    return (p == 1 and res.h > res.a) or (p == 2 and res.h == res.a) or (p == 3 and res.h < res.a)
                end,
            },
            {
                name = "Goals 2.5",
                labels = { "Over 2.5", "Under 2.5" },
                odds = { price(1 - under), price(under) },
                wins = function(res: any, p: number): boolean
                    return (p == 1) == (res.h + res.a > 2)
                end,
            },
        }
    end,
    live = function(m: Match, f: number): (string, string, string)
        local g = f * 105 -- 45 minutes, 15 of half time, 45 minutes
        if g >= 45 and g < 60 then
            local h, a = football_score(m, 45)
            return tostring(h), tostring(a), "HT"
        end
        local minute = math.clamp(math.floor(if g < 45 then g else g - 15), 0, 90)
        local h, a = football_score(m, minute)
        return tostring(h), tostring(a), tostring(minute) .. "'"
    end,
    final = function(m: Match): string
        return string.format("%d - %d", m.res.h, m.res.a)
    end,
}

-- American football ---------------------------------------------------------

local function gridiron_sim(rh: number, ra: number): Sim
    return function(r: () -> number): any
        local ev = {}
        local h, a = 0, 0
        for side = 1, 2 do
            local d = (if side == 1 then rh - ra else ra - rh) / 10 + (if side == 1 then 0.3 else 0)
            for drive = 1, 11 do
                local x = r()
                local td = 0.2 + 0.025 * d
                local pts = if x < td then 7 elseif x < td + 0.13 then 3 else 0
                if pts > 0 then
                    table.insert(ev, { f = (drive - 1 + r()) / 11, home = side == 1, pts = pts })
                    if side == 1 then
                        h += pts
                    else
                        a += pts
                    end
                end
            end
        end
        if h == a then -- overtime field goal
            local home = r() < 0.5
            table.insert(ev, { f = 0.999, home = home, pts = 3 })
            if home then
                h += 3
            else
                a += 3
            end
        end
        table.sort(ev, function(x, y)
            return x.f < y.f
        end)
        return { ev = ev, h = h, a = a }
    end
end

SPORTS[2] = {
    id = "gridiron", name = "Am. Football", league = "Leonida Gridiron League",
    duration = 190, race = false, icon = right_cell(46),
    fixtures = function(_d: number, wd: number, r: () -> number): { number }
        if wd == 0 then
            return { 780, 985 }
        elseif wd == 1 or (wd == 4 and r() < 0.6) then -- Monday and some Thursday nights
            return { 1215 }
        end
        return {}
    end,
    build = function(m: Match, r: () -> number, mc: () -> number)
        local a, b = pick_two(r, #GRIDIRON)
        m.home, m.away = GRIDIRON[a], GRIDIRON[b]
        local sim = gridiron_sim(m.home.rating, m.away.rating)
        m.markets = points_markets(m, run(SAMPLES, sim, mc), "Total points")
        m.res = sim(r)
    end,
    live = function(m: Match, f: number): (string, string, string)
        local h, a = 0, 0
        for _, e in m.res.ev do
            if e.f <= f then
                if e.home then
                    h += e.pts
                else
                    a += e.pts
                end
            end
        end
        local q = math.min(4, math.floor(f * 4) + 1)
        return tostring(h), tostring(a), "Q" .. q .. " " .. mmss((1 - (f * 4 - (q - 1))) * 15)
    end,
    final = function(m: Match): string
        return string.format("%d - %d", m.res.h, m.res.a)
    end,
}

-- Basketball --------------------------------------------------------------

local function hoops_sim(rh: number, ra: number): Sim
    return function(r: () -> number): any
        local qh, qa = {}, {}
        local h, a = 0, 0
        local edge = (rh - ra) * 0.12
        for q = 1, 4 do
            qh[q] = math.max(12, math.floor(27.5 + edge + 0.8 + normal(r) * 5 + 0.5))
            qa[q] = math.max(12, math.floor(27.5 - edge + normal(r) * 5 + 0.5))
            h += qh[q]
            a += qa[q]
        end
        while h == a do -- overtime
            local oh = math.max(4, math.floor(10 + edge / 3 + normal(r) * 3 + 0.5))
            local oa = math.max(4, math.floor(10 - edge / 3 + normal(r) * 3 + 0.5))
            table.insert(qh, oh)
            table.insert(qa, oa)
            h += oh
            a += oa
        end
        return { qh = qh, qa = qa, h = h, a = a }
    end
end

SPORTS[3] = {
    id = "hoops", name = "Basketball", league = "Leonida Hoops League",
    duration = 140, race = false, icon = right_cell(47),
    fixtures = function(_d: number, _wd: number, r: () -> number): { number }
        if r() < 0.55 then
            return table.move({ 1170, 1320 }, 1, 1 + math.floor(r() * 2), 1, {})
        end
        return {}
    end,
    build = function(m: Match, r: () -> number, mc: () -> number)
        local a, b = pick_two(r, #HOOPS)
        m.home, m.away = HOOPS[a], HOOPS[b]
        local sim = hoops_sim(m.home.rating, m.away.rating)
        m.markets = points_markets(m, run(SAMPLES, sim, mc), "Total points")
        m.res = sim(r)
    end,
    live = function(m: Match, f: number): (string, string, string)
        local periods = #m.res.qh
        local pos = f * periods
        local done = math.min(periods, math.floor(pos))
        local part = pos - done
        local h, a = 0, 0
        for q = 1, done do
            h += m.res.qh[q]
            a += m.res.qa[q]
        end
        if done < periods then
            h += math.floor(m.res.qh[done + 1] * part)
            a += math.floor(m.res.qa[done + 1] * part)
        end
        local q = math.min(periods, done + 1)
        local label = if q <= 4 then "Q" .. q else "OT"
        local length = if q <= 4 then 12 else 5
        return tostring(h), tostring(a), label .. " " .. mmss((1 - part) * length)
    end,
    final = function(m: Match): string
        return string.format("%d - %d", m.res.h, m.res.a)
    end,
}

-- Tennis --------------------------------------------------------------------

local function tennis_sim(rh: number, ra: number): Sim
    local q = 1 / (1 + math.exp(-(rh - ra) / 14))
    return function(r: () -> number): any
        local sets = {}
        local wh, wa = 0, 0
        while wh < 2 and wa < 2 do
            local home = r() < q
            local x = r()
            local w, l = 6, math.floor(r() * 5)
            if x < 0.15 then
                w, l = 7, 6
            elseif x < 0.3 then
                w, l = 7, 5
            end
            table.insert(sets, if home then { w, l } else { l, w })
            if home then
                wh += 1
            else
                wa += 1
            end
        end
        return { sets = sets, h = wh, a = wa, first = if sets[1][1] > sets[1][2] then 1 else 2 }
    end
end

SPORTS[4] = {
    id = "tennis", name = "Tennis", league = "Leonida Open",
    duration = 120, race = false, icon = right_cell(48),
    fixtures = function(d: number, wd: number, _r: () -> number): { number }
        -- tournaments run Monday to Sunday, and not every week
        local week = (d + 3) // 7
        local wr = make_rng(state.seed + week * 3571 + 17)
        if wr() >= 0.6 then
            return {}
        end
        return if wd == 0 then { 900 } else { 660, 840, 1020 }
    end,
    build = function(m: Match, r: () -> number, mc: () -> number)
        local a, b = pick_two(r, #TENNIS)
        m.home, m.away = TENNIS[a], TENNIS[b]
        local sim = tennis_sim(m.home.rating, m.away.rating)
        local samples = run(SAMPLES, sim, mc)
        local function winner(res: any, p: number): boolean
            return (res.h > res.a) == (p == 1)
        end
        local function first(res: any, p: number): boolean
            return res.first == p
        end
        local function sets(res: any, p: number): boolean
            return (#res.sets == 2) == (p == 1)
        end
        m.markets = {
            { name = "Winner", labels = { m.home.short, m.away.short }, odds = market_odds(samples, winner, 2), wins = winner },
            { name = "First set", labels = { m.home.short, m.away.short }, odds = market_odds(samples, first, 2), wins = first },
            { name = "Sets", labels = { "2 sets", "3 sets" }, odds = market_odds(samples, sets, 2), wins = sets },
        }
        m.res = sim(r)
    end,
    live = function(m: Match, f: number): (string, string, string)
        local n = #m.res.sets
        local pos = f * n
        local done = math.min(n, math.floor(pos))
        local hs, as_ = {}, {}
        for i = 1, done do
            table.insert(hs, tostring(m.res.sets[i][1]))
            table.insert(as_, tostring(m.res.sets[i][2]))
        end
        if done < n then
            local s = m.res.sets[done + 1]
            local part = pos - done
            table.insert(hs, tostring(math.floor(s[1] * part)))
            table.insert(as_, tostring(math.floor(s[2] * part)))
        end
        return table.concat(hs, "  "), table.concat(as_, "  "), "Set " .. tostring(math.min(n, done + 1))
    end,
    final = function(m: Match): string
        local parts = {}
        for _, s in m.res.sets do
            table.insert(parts, s[1] .. "-" .. s[2])
        end
        return table.concat(parts, "  ")
    end,
}

-- Horse racing ----------------------------------------------------------------

local RUNNERS = 8

local function race_sim(field: { Side }): Sim
    return function(r: () -> number): any
        local perf, order = {}, {}
        for i, h in field do
            perf[i] = h.rating + normal(r) * 7
            order[i] = i
        end
        table.sort(order, function(x, y)
            return perf[x] > perf[y]
        end)
        local place = {}
        for p, i in order do
            place[i] = p
        end
        return { perf = perf, order = order, place = place }
    end
end

SPORTS[5] = {
    id = "racing", name = "Racing", league = "Vice City Downs",
    duration = 6, race = true, icon = right_cell(49),
    fixtures = function(_d: number, wd: number, r: () -> number): { number }
        local first, n = 0, 0
        if wd == 3 or wd == 6 then -- race meetings
            first, n = 810, 4 + math.floor(r() * 3)
        elseif wd == 5 and r() < 0.5 then -- Friday evening meeting
            first, n = 1110, 4
        end
        local list = {}
        for i = 1, n do
            list[i] = first + (i - 1) * 35
        end
        return list
    end,
    build = function(m: Match, r: () -> number, mc: () -> number)
        local pool = table.clone(HORSES)
        for i = #pool, 2, -1 do
            local j = math.floor(r() * i) + 1
            pool[i], pool[j] = pool[j], pool[i]
        end
        local field = {}
        for i = 1, RUNNERS do
            field[i] = pool[i]
        end
        m.field = field
        m.home, m.away = field[1], field[2]
        local sim = race_sim(field)
        local samples = run(SAMPLES, sim, mc)
        local function win(res: any, p: number): boolean
            return res.place[p] == 1
        end
        local function top3(res: any, p: number): boolean
            return res.place[p] <= 3
        end
        local names = {}
        for i, h in field do
            names[i] = h.short
        end
        m.markets = {
            { name = "Win", labels = names, odds = market_odds(samples, win, RUNNERS), wins = win },
            { name = "Top 3", labels = table.clone(names), odds = market_odds(samples, top3, RUNNERS), wins = top3 },
        }
        local res = sim(r)
        res.jit = {}
        for i = 1, RUNNERS do
            res.jit[i] = r() * 6.28
        end
        m.res = res
    end,
    live = function(m: Match, f: number): (string, string, string)
        return "", "", string.format("Furlong %d of 8", math.clamp(math.floor(f * 8) + 1, 1, 8))
    end,
    final = function(m: Match): string
        return "Won by " .. (m.field :: { Side })[m.res.order[1]].short
    end,
}

-- The runners' order at a moment of the race (1 = in front).
local function race_order(m: Match, f: number): { number }
    local field = m.field :: { Side }
    if f >= 1 then
        return m.res.order
    end
    local v = {}
    local order = {}
    for i = 1, #field do
        v[i] = m.res.perf[i] * f + 9 * math.sin(m.res.jit[i] + f * 7) * (1 - f)
        order[i] = i
    end
    table.sort(order, function(x, y)
        return v[x] > v[y]
    end)
    return order
end

-- Cricket -------------------------------------------------------------------

local function cricket_sim(rh: number, ra: number): Sim
    return function(r: () -> number): any
        local first = if r() < 0.5 then 1 else 2
        local r_first = if first == 1 then rh else ra
        local r_second = if first == 1 then ra else rh
        local r1 = math.clamp(math.floor(158 + (r_first - r_second) * 0.8 + normal(r) * 22 + 0.5), 80, 240)
        local w1 = math.clamp(math.floor(6 + normal(r) * 2 + 0.5), 2, 10)
        local try = math.floor(158 + (r_second - r_first) * 0.8 + normal(r) * 22 + 0.5)
        local r2, w2, o2, chased
        if try > r1 then
            chased = true
            r2 = r1 + 1 + math.floor(r() * 5)
            o2 = 12 + r() * 7.9
            w2 = math.clamp(math.floor(4 + normal(r) * 2 + 0.5), 1, 9)
        else
            chased = false
            r2 = math.max(60, try)
            o2 = 20
            w2 = math.clamp(math.floor(7 + normal(r) * 2 + 0.5), 3, 10)
            if r2 == r1 then -- super over
                chased = r() < 0.5
            end
        end
        local winner = if chased then (if first == 1 then 2 else 1) else first
        return { first = first, r1 = r1, w1 = w1, r2 = r2, w2 = w2, o2 = o2, winner = winner }
    end
end

local function cricket_line(runs: number, wickets: number): string
    return if wickets >= 10 then tostring(runs) else runs .. "/" .. wickets
end

SPORTS[6] = {
    id = "cricket", name = "Cricket", league = "Leonida Premier T20",
    duration = 200, race = false, icon = right_cell(50),
    fixtures = function(_d: number, wd: number, r: () -> number): { number }
        if wd == 5 then
            return { 1140 }
        elseif wd == 6 and r() < 0.7 then
            return { 900 }
        elseif wd == 0 and r() < 0.5 then
            return { 840 }
        end
        return {}
    end,
    build = function(m: Match, r: () -> number, mc: () -> number)
        local a, b = pick_two(r, #CRICKET)
        m.home, m.away = CRICKET[a], CRICKET[b]
        local sim = cricket_sim(m.home.rating, m.away.rating)
        local samples = run(SAMPLES, sim, mc)
        local firsts = {}
        for i, s in samples do
            firsts[i] = s.r1
        end
        local line = math.floor(median(firsts)) + 0.5
        local function winner(res: any, p: number): boolean
            return res.winner == p
        end
        local function inns(res: any, p: number): boolean
            return (res.r1 > line) == (p == 1)
        end
        m.markets = {
            { name = "Winner", labels = { m.home.short, m.away.short }, odds = market_odds(samples, winner, 2), wins = winner },
            {
                name = "1st innings runs",
                labels = { "Over " .. line_text(line), "Under " .. line_text(line) },
                odds = market_odds(samples, inns, 2),
                wins = inns,
            },
        }
        m.res = sim(r)
    end,
    live = function(m: Match, f: number): (string, string, string)
        local s = m.res
        local bat1, bat2 = "", ""
        local status
        if f < 0.5 then
            local p = f * 2
            bat1 = cricket_line(math.floor(s.r1 * p), math.floor(s.w1 * p))
            status = "1st inns · " .. overs_text(p * 20) .. " ov"
        else
            local overs = math.min(s.o2, (f - 0.5) * 2 * 20)
            local p = overs / s.o2
            bat1 = cricket_line(s.r1, s.w1)
            bat2 = cricket_line(math.floor(s.r2 * p), math.floor(s.w2 * p))
            status = "Target " .. (s.r1 + 1) .. " · " .. overs_text(overs) .. " ov"
        end
        if s.first == 1 then
            return bat1, bat2, status
        end
        return bat2, bat1, status
    end,
    final = function(m: Match): string
        local s = m.res
        local one, two = cricket_line(s.r1, s.w1), cricket_line(s.r2, s.w2)
        if s.first == 1 then
            return one .. "  v  " .. two
        end
        return two .. "  v  " .. one
    end,
}

-- Schedule ------------------------------------------------------------------
-- Fixtures follow the game's own calendar and clock. A match is known by its
-- sport and k = day * 10 + its number that day; times are game minutes.

local DAY = 1440
local WEEKDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }

local now = 0.0 -- game minutes since 1 Jan 1970, read from the game clock each tick
local clock_ok = false

local function days_from_civil(y: number, mo: number, d: number): number
    y -= if mo <= 2 then 1 else 0
    local era = y // 400
    local yoe = y - era * 400
    local doy = (153 * (mo + (if mo > 2 then -3 else 9)) + 2) // 5 + d - 1
    local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
    return era * 146097 + doe - 719468
end

local wd_shift = 0 -- lines our weekdays up with the game's own

local function weekday(d: number): number -- 0 = Sunday
    return (d + 4 + wd_shift) % 7
end

local function read_clock()
    local function get(name: string): number?
        local ok, v = pcall(vise.native.call, "CLOCK::" .. name, "->i32")
        return if ok and type(v) == "number" then v else nil
    end
    local y, mo, d = get("GET_CLOCK_YEAR"), get("GET_CLOCK_MONTH"), get("GET_CLOCK_DAY_OF_MONTH")
    local h, mi, se = get("GET_CLOCK_HOURS"), get("GET_CLOCK_MINUTES"), get("GET_CLOCK_SECONDS")
    if y == nil or mo == nil or d == nil or h == nil or mi == nil then
        clock_ok = false
        return
    end
    clock_ok = true
    -- the game counts months from 0
    now = days_from_civil(y :: number, (mo :: number) + 1, d :: number) * DAY + (h :: number) * 60 + (mi :: number)
        + (se or 0) / 60
    local game_wd = get("GET_CLOCK_DAY_OF_WEEK")
    if game_wd ~= nil and game_wd >= 0 and game_wd <= 6 then
        local shift = (game_wd - (now // DAY + 4)) % 7
        if shift ~= wd_shift then
            wd_shift = shift
            table.clear(fixture_cache)
            table.clear(cache)
        end
    end
end

local fixture_cache: { [number]: { number } } = {}

-- Start times (game minutes) of a sport's fixtures on day d.
local function fixtures(s: number, d: number): { number }
    local key = s * 1000000 + d
    local list = fixture_cache[key]
    if list == nil then
        local r = make_rng(state.seed + s * 7777 + d * 104729)
        r()
        local times = SPORTS[s].fixtures(d, weekday(d), r)
        list = {}
        for i, t in times do
            list[i] = d * DAY + t
        end
        fixture_cache[key] = list
    end
    return list
end

local function kickoff_of(s: number, k: number): number
    local t = fixtures(s, k // 10)[k % 10 + 1]
    return t or math.huge
end

local cache: { [number]: Match } = {}
local cache_n = 0
local build_budget = 1 -- new matches the screen may work out this frame

local function match(s: number, k: number): Match
    local key = s * 100000000 + k
    local m = cache[key]
    if m ~= nil then
        return m
    end
    if cache_n > 200 then
        table.clear(cache)
        cache_n = 0
    end
    local sp = SPORTS[s]
    local seed = state.seed + s * 1000003 + k * 7919
    local r = make_rng(seed)
    for _ = 1, 4 do
        r()
    end
    local mc = make_rng(seed + 555557)
    local made: any = { sport = s, k = k, kickoff = kickoff_of(s, k) }
    sp.build(made, r, mc)
    m = made :: Match
    cache[key] = m
    cache_n += 1
    return m
end

-- For drawing: a match already worked out, or a new one if this frame still
-- has room. nil means "show it as loading".
local function try_match(s: number, k: number): Match?
    local m = cache[s * 100000000 + k]
    if m ~= nil then
        return m
    end
    if build_budget <= 0 then
        return nil
    end
    build_budget -= 1
    return match(s, k)
end

local function progress(m: Match): number
    return math.clamp((now - m.kickoff) / SPORTS[m.sport].duration, 0, 1)
end

local function finished(m: Match): boolean
    return now >= m.kickoff + SPORTS[m.sport].duration
end

local function started(m: Match): boolean
    return now >= m.kickoff
end

local function pick_label(m: Match, market: number, pick: number): string
    return m.markets[market].labels[pick]
end

local function bet_wins(b: Bet, m: Match): boolean
    return m.markets[b.market].wins(m.res, b.pick)
end

local function race_no(m: Match): number
    return m.k % 10 + 1
end

local function fixture_name(m: Match): string
    if SPORTS[m.sport].race then
        return "Race " .. tostring(race_no(m))
    end
    return m.home.code .. " v " .. m.away.code
end

-- "Starts in 25 min", "Today 7:30 PM", "Tomorrow 2:30 PM", "Sat 9:30 PM" (US style, game time)
local function when_text(kickoff: number): string
    local mins = kickoff - now
    if mins <= 0 then
        return "Now"
    elseif mins < 60 then
        return "Starts in " .. math.max(1, math.floor(mins)) .. " min"
    end
    local d, today = kickoff // DAY, now // DAY
    local t = math.floor(kickoff % DAY)
    local h = t // 60
    local hm = string.format("%d:%02d %s", if h % 12 == 0 then 12 else h % 12, t % 60, if h < 12 then "AM" else "PM")
    if d == today then
        return "Today " .. hm
    elseif d == today + 1 then
        return "Tomorrow " .. hm
    end
    return WEEKDAYS[weekday(d) + 1] .. " " .. hm
end

local LOOKAHEAD = 7 -- days of fixtures on offer

local function upcoming(s: number): { number }
    local list = {}
    local today = now // DAY
    for d = today, today + LOOKAHEAD do
        for i, t in fixtures(s, d) do
            if t > now and #list < UPCOMING then
                table.insert(list, d * 10 + i - 1)
            end
        end
    end
    return list
end

local function live(s: number): { number }
    local list = {}
    local today = now // DAY
    local dur = SPORTS[s].duration
    for d = today - 1, today do
        for i, t in fixtures(s, d) do
            if t <= now and now < t + dur then
                table.insert(list, d * 10 + i - 1)
            end
        end
    end
    return list
end

-- ------------------------------------------------------------------ money --

local cash_ok = false

local function wallet(delta: number): number
    if not cash_ok then
        return -1
    end
    local ok, v = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", WALLET, delta)
    return if ok and type(v) == "number" then v else -1
end

-- --------------------------------------------------------------- toasts --

local toast: { text: string, good: boolean, until_t: number }? = nil

local function notify(text: string, good: boolean)
    toast = { text = text, good = good, until_t = vise.time.clock() + 6 }
    log(text)
end

-- --------------------------------------------------------------- settle --

local function pay_pending()
    if state.pending <= 0 then
        return
    end
    local before = wallet(0)
    if before < 0 then
        return
    end
    local after = wallet(state.pending)
    if after >= 0 then
        state.pending = math.max(0, state.pending - math.max(0, after - before))
        dirty = true
    end
end

local function result_line(m: Match): string
    local sp = SPORTS[m.sport]
    if sp.race then
        return sp.final(m)
    end
    return m.home.code .. " " .. sp.final(m) .. " " .. m.away.code
end

local function settle()
    local changed = false
    for _, b in state.bets do
        if b.state == 0 and SPORTS[b.sport] ~= nil then
            local m = match(b.sport, b.match)
            if m.kickoff == math.huge then -- its fixture is gone: give the stake back
                b.state, b.payout = 1, b.stake
                state.pending += b.stake
                state.returned += b.stake
                notify("Fixture cancelled · " .. money(b.stake) .. " refunded", true)
                changed = true
            elseif finished(m) then
                if bet_wins(b, m) then
                    b.state = 1
                    b.payout = math.floor(b.stake * b.odds / 100)
                    state.pending += b.payout
                    state.returned += b.payout
                    notify(string.format("WON %s · %s · +%s", pick_label(m, b.market, b.pick), result_line(m),
                        money(b.payout)), true)
                else
                    b.state = 2
                    notify(string.format("Lost %s · %s", pick_label(m, b.market, b.pick), result_line(m)), false)
                end
                changed = true
            end
        end
    end
    if changed then
        -- keep every open bet and the newest settled ones
        local kept: { Bet } = {}
        local settled = 0
        for i = #state.bets, 1, -1 do
            local b = state.bets[i]
            if b.state == 0 or settled < KEEP_SETTLED then
                if b.state ~= 0 then
                    settled += 1
                end
                table.insert(kept, 1, b)
            end
        end
        state.bets = kept
        dirty = true
    end
    pay_pending()
end

local function open_count(): number
    local n = 0
    for _, b in state.bets do
        if b.state == 0 then
            n += 1
        end
    end
    return n
end

local function place_bet(s: number, k: number, market: number, pick: number, stake: number): (boolean, string)
    local m = match(s, k)
    if started(m) then
        return false, "Betting closed"
    end
    if open_count() >= MAX_OPEN then
        return false, "Max " .. MAX_OPEN .. " open bets"
    end
    local before = wallet(0)
    if before < 0 then
        return false, "Bank unavailable"
    end
    if before < stake then
        return false, "Not enough money in BuckMe"
    end
    local after = wallet(-stake)
    if after < 0 or before - after ~= stake then
        if after >= 0 and after < before then
            wallet(before - after) -- give back a partial debit
        end
        return false, "Payment failed"
    end
    local odds = m.markets[market].odds[pick]
    table.insert(state.bets, {
        id = state.next_id, sport = s, match = k, market = market, pick = pick,
        stake = stake, odds = odds, state = 0, payout = 0,
    })
    state.next_id += 1
    state.wagered += stake
    dirty = true
    persist()
    return true, string.format("Bet placed · %s @ %s", pick_label(m, market, pick), odds_text(odds))
end

-- An open bet can be taken back before the start; the stake is paid back.
local function cancel_bet(id: number): (boolean, string)
    for i, b in state.bets do
        if b.id == id and b.state == 0 then
            if started(match(b.sport, b.match)) then
                return false, "Too late, it has started"
            end
            local before = wallet(0)
            if before < 0 then
                return false, "Bank unavailable, try again"
            end
            local after = wallet(b.stake)
            local paid = if after >= 0 then math.max(0, after - before) else 0
            if paid < b.stake then
                state.pending += b.stake - paid -- the rest is paid when the bank answers
            end
            table.remove(state.bets, i)
            state.wagered = math.max(0, state.wagered - b.stake)
            dirty = true
            persist()
            return true, "Bet cancelled · " .. money(b.stake) .. " back"
        end
    end
    return false, "Bet not found"
end

-- ---------------------------------------------------------- phone screen --
-- The app is drawn onto the phone in the player's hand: a render target of
-- ours goes on the phone model while the app is open and the phone's own
-- screen comes back when it closes. Text comes from our own font atlas
-- (DM Sans, SIL Open Font License), since script text cannot be drawn there.
-- The same picture holds every club, player and horse logo (original designs).

local FONT_PX = 48
local FACES = {
    regular = { ascent = 48.00, descent = 15.00, glyphs = {
        [32] = { 150, 2, 0, 0, -2.0, 46.0, 12.0 },
        [33] = { 152, 2, 11, 39, 1.0, 12.0, 13.0 },
        [34] = { 165, 2, 17, 15, -1.0, 9.0, 15.0 },
        [35] = { 184, 2, 40, 39, 0.0, 11.0, 39.0 },
        [36] = { 226, 2, 28, 47, 0.0, 8.0, 28.0 },
        [37] = { 256, 2, 41, 40, -1.0, 11.0, 39.0 },
        [38] = { 299, 2, 38, 40, -1.0, 11.0, 36.0 },
        [39] = { 339, 2, 10, 15, -1.0, 9.0, 8.0 },
        [40] = { 351, 2, 19, 50, 0.0, 7.0, 18.0 },
        [41] = { 372, 2, 20, 50, -1.0, 7.0, 18.0 },
        [42] = { 394, 2, 22, 23, 1.0, 10.0, 24.0 },
        [43] = { 418, 2, 27, 26, 0.0, 21.0, 27.0 },
        [44] = { 447, 2, 13, 16, -2.0, 40.0, 10.0 },
        [45] = { 462, 2, 24, 10, 1.0, 29.0, 27.0 },
        [46] = { 488, 2, 11, 11, 0.0, 40.0, 10.0 },
        [47] = { 501, 2, 22, 46, -1.0, 9.0, 19.0 },
        [48] = { 525, 2, 33, 40, 0.0, 11.0, 33.0 },
        [49] = { 560, 2, 16, 38, -1.0, 12.0, 16.0 },
        [50] = { 578, 2, 28, 39, 0.0, 11.0, 28.0 },
        [51] = { 608, 2, 28, 40, 0.0, 11.0, 29.0 },
        [52] = { 638, 2, 32, 38, -1.0, 12.0, 30.0 },
        [53] = { 672, 2, 28, 39, 1.0, 12.0, 29.0 },
        [54] = { 702, 2, 30, 40, 0.0, 11.0, 30.0 },
        [55] = { 734, 2, 27, 38, -1.0, 12.0, 26.0 },
        [56] = { 763, 2, 28, 40, 1.0, 11.0, 30.0 },
        [57] = { 793, 2, 30, 40, 0.0, 11.0, 30.0 },
        [58] = { 825, 2, 11, 30, 0.0, 21.0, 10.0 },
        [59] = { 838, 2, 13, 35, -1.0, 21.0, 12.0 },
        [60] = { 853, 2, 23, 27, 2.0, 21.0, 27.0 },
        [61] = { 878, 2, 25, 20, 1.0, 24.0, 27.0 },
        [62] = { 905, 2, 23, 27, 2.0, 21.0, 27.0 },
        [63] = { 930, 2, 27, 40, -1.0, 11.0, 25.0 },
        [64] = { 959, 2, 47, 45, 1.0, 15.0, 49.0 },
        [65] = { 150, 54, 35, 38, -1.0, 12.0, 33.0 },
        [66] = { 187, 54, 29, 38, 1.0, 12.0, 29.0 },
        [67] = { 218, 54, 35, 40, 0.0, 11.0, 35.0 },
        [68] = { 255, 54, 33, 38, 1.0, 12.0, 33.0 },
        [69] = { 290, 54, 26, 38, 1.0, 12.0, 27.0 },
        [70] = { 318, 54, 26, 38, 1.0, 12.0, 26.0 },
        [71] = { 346, 54, 36, 40, 0.0, 11.0, 37.0 },
        [72] = { 384, 54, 31, 38, 1.0, 12.0, 33.0 },
        [73] = { 417, 54, 10, 38, 1.0, 12.0, 12.0 },
        [74] = { 429, 54, 25, 39, -1.0, 12.0, 25.0 },
        [75] = { 456, 54, 29, 38, 1.0, 12.0, 29.0 },
        [76] = { 487, 54, 25, 38, 1.0, 12.0, 26.0 },
        [77] = { 514, 54, 39, 38, 1.0, 12.0, 41.0 },
        [78] = { 555, 54, 32, 38, 1.0, 12.0, 34.0 },
        [79] = { 589, 54, 38, 40, 0.0, 11.0, 37.0 },
        [80] = { 629, 54, 28, 38, 1.0, 12.0, 28.0 },
        [81] = { 659, 54, 38, 44, 0.0, 11.0, 37.0 },
        [82] = { 699, 54, 28, 38, 1.0, 12.0, 29.0 },
        [83] = { 729, 54, 28, 40, 0.0, 11.0, 28.0 },
        [84] = { 759, 54, 30, 38, -1.0, 12.0, 27.0 },
        [85] = { 791, 54, 30, 39, 1.0, 12.0, 32.0 },
        [86] = { 823, 54, 36, 38, -2.0, 12.0, 33.0 },
        [87] = { 861, 54, 49, 38, -1.0, 12.0, 47.0 },
        [88] = { 912, 54, 32, 38, -1.0, 12.0, 30.0 },
        [89] = { 946, 54, 32, 38, -2.0, 12.0, 29.0 },
        [90] = { 980, 54, 27, 38, 0.0, 12.0, 27.0 },
        [91] = { 1009, 54, 15, 51, 1.0, 7.0, 16.0 },
        [92] = { 150, 107, 22, 46, -1.0, 9.0, 19.0 },
        [93] = { 174, 107, 15, 51, 0.0, 7.0, 16.0 },
        [94] = { 191, 107, 32, 29, -1.0, 12.0, 31.0 },
        [95] = { 225, 107, 31, 10, 1.0, 47.0, 33.0 },
        [96] = { 258, 107, 15, 14, -2.0, 10.0, 11.0 },
        [97] = { 275, 107, 26, 30, 0.0, 21.0, 27.0 },
        [98] = { 303, 107, 30, 40, 1.0, 11.0, 30.0 },
        [99] = { 335, 107, 28, 30, 0.0, 21.0, 28.0 },
        [100] = { 365, 107, 30, 40, 0.0, 11.0, 31.0 },
        [101] = { 397, 107, 28, 30, 0.0, 21.0, 28.0 },
        [102] = { 427, 107, 19, 39, -1.0, 11.0, 17.0 },
        [103] = { 448, 107, 29, 41, -1.0, 21.0, 27.0 },
        [104] = { 479, 107, 27, 39, 1.0, 11.0, 28.0 },
        [105] = { 508, 107, 12, 39, 0.0, 11.0, 12.0 },
        [106] = { 522, 107, 16, 50, -4.0, 11.0, 12.0 },
        [107] = { 540, 107, 26, 39, 1.0, 11.0, 25.0 },
        [108] = { 568, 107, 10, 39, 1.0, 11.0, 11.0 },
        [109] = { 580, 107, 42, 29, 1.0, 21.0, 44.0 },
        [110] = { 624, 107, 27, 29, 1.0, 21.0, 28.0 },
        [111] = { 653, 107, 29, 30, 0.0, 21.0, 29.0 },
        [112] = { 684, 107, 30, 40, 1.0, 21.0, 30.0 },
        [113] = { 716, 107, 30, 40, 0.0, 21.0, 31.0 },
        [114] = { 748, 107, 19, 29, 1.0, 21.0, 18.0 },
        [115] = { 769, 107, 26, 30, -1.0, 21.0, 25.0 },
        [116] = { 797, 107, 21, 35, -1.0, 15.0, 19.0 },
        [117] = { 820, 107, 27, 30, 0.0, 21.0, 28.0 },
        [118] = { 849, 107, 28, 29, -1.0, 21.0, 26.0 },
        [119] = { 879, 107, 40, 29, -1.0, 21.0, 37.0 },
        [120] = { 921, 107, 28, 29, -2.0, 21.0, 25.0 },
        [121] = { 951, 107, 31, 40, -2.0, 21.0, 27.0 },
        [122] = { 984, 107, 24, 29, -1.0, 21.0, 22.0 },
        [123] = { 150, 160, 19, 51, 2.0, 7.0, 21.0 },
        [124] = { 171, 160, 10, 44, 1.0, 11.0, 12.0 },
        [125] = { 183, 160, 20, 51, 0.0, 7.0, 21.0 },
        [126] = { 205, 160, 27, 13, 0.0, 26.0, 27.0 },
        [183] = { 234, 160, 11, 11, 0.0, 26.0, 10.0 },
        [8212] = { 247, 160, 41, 9, 1.0, 29.0, 43.0 },
        [8230] = { 290, 160, 29, 11, 0.0, 40.0, 29.0 },
        [8364] = { 321, 160, 39, 40, -1.0, 11.0, 37.0 },
    } },
    bold = { ascent = 48.00, descent = 15.00, glyphs = {
        [32] = { 362, 160, 0, 0, -2.0, 46.0, 11.0 },
        [33] = { 364, 160, 13, 39, 1.0, 12.0, 15.0 },
        [34] = { 379, 160, 19, 16, -1.0, 9.0, 18.0 },
        [35] = { 400, 160, 43, 39, -1.0, 11.0, 41.0 },
        [36] = { 445, 160, 29, 47, 0.0, 8.0, 29.0 },
        [37] = { 476, 160, 44, 40, 0.0, 11.0, 43.0 },
        [38] = { 522, 160, 40, 40, -1.0, 11.0, 37.0 },
        [39] = { 564, 160, 11, 16, -1.0, 9.0, 9.0 },
        [40] = { 577, 160, 20, 50, 0.0, 7.0, 19.0 },
        [41] = { 599, 160, 21, 50, -1.0, 7.0, 19.0 },
        [42] = { 622, 160, 23, 23, 1.0, 10.0, 25.0 },
        [43] = { 647, 160, 28, 27, 0.0, 21.0, 28.0 },
        [44] = { 677, 160, 14, 17, -1.0, 39.0, 12.0 },
        [45] = { 693, 160, 25, 10, 1.0, 29.0, 28.0 },
        [46] = { 720, 160, 13, 13, 0.0, 38.0, 12.0 },
        [47] = { 735, 160, 23, 48, -1.0, 8.0, 21.0 },
        [48] = { 760, 160, 34, 40, 0.0, 11.0, 34.0 },
        [49] = { 796, 160, 18, 38, -1.0, 12.0, 17.0 },
        [50] = { 816, 160, 28, 39, 0.0, 11.0, 28.0 },
        [51] = { 846, 160, 29, 40, 0.0, 11.0, 29.0 },
        [52] = { 877, 160, 32, 38, 0.0, 12.0, 31.0 },
        [53] = { 911, 160, 29, 39, 1.0, 12.0, 30.0 },
        [54] = { 942, 160, 30, 40, 0.0, 11.0, 30.0 },
        [55] = { 974, 160, 28, 38, -1.0, 12.0, 26.0 },
        [56] = { 2, 213, 30, 40, 0.0, 11.0, 30.0 },
        [57] = { 34, 213, 31, 40, 0.0, 11.0, 30.0 },
        [58] = { 67, 213, 13, 30, 0.0, 21.0, 12.0 },
        [59] = { 82, 213, 15, 35, -1.0, 21.0, 13.0 },
        [60] = { 99, 213, 24, 27, 2.0, 21.0, 28.0 },
        [61] = { 125, 213, 26, 22, 1.0, 23.0, 28.0 },
        [62] = { 153, 213, 24, 27, 2.0, 21.0, 28.0 },
        [63] = { 179, 213, 27, 40, -1.0, 11.0, 26.0 },
        [64] = { 208, 213, 48, 47, 1.0, 14.0, 50.0 },
        [65] = { 258, 213, 36, 38, -1.0, 12.0, 34.0 },
        [66] = { 296, 213, 30, 38, 1.0, 12.0, 31.0 },
        [67] = { 328, 213, 36, 40, 0.0, 11.0, 35.0 },
        [68] = { 366, 213, 33, 38, 1.0, 12.0, 34.0 },
        [69] = { 401, 213, 27, 38, 1.0, 12.0, 28.0 },
        [70] = { 430, 213, 27, 38, 1.0, 12.0, 27.0 },
        [71] = { 459, 213, 37, 40, 0.0, 11.0, 37.0 },
        [72] = { 498, 213, 32, 38, 1.0, 12.0, 34.0 },
        [73] = { 532, 213, 11, 38, 1.0, 12.0, 13.0 },
        [74] = { 545, 213, 26, 39, -1.0, 12.0, 26.0 },
        [75] = { 573, 213, 32, 38, 1.0, 12.0, 31.0 },
        [76] = { 607, 213, 26, 38, 1.0, 12.0, 27.0 },
        [77] = { 635, 213, 41, 38, 1.0, 12.0, 43.0 },
        [78] = { 678, 213, 33, 38, 1.0, 12.0, 35.0 },
        [79] = { 713, 213, 38, 40, 0.0, 11.0, 38.0 },
        [80] = { 753, 213, 29, 38, 1.0, 12.0, 29.0 },
        [81] = { 784, 213, 38, 45, 0.0, 11.0, 38.0 },
        [82] = { 824, 213, 30, 38, 1.0, 12.0, 30.0 },
        [83] = { 856, 213, 29, 40, 0.0, 11.0, 29.0 },
        [84] = { 887, 213, 31, 38, -1.0, 12.0, 29.0 },
        [85] = { 920, 213, 31, 39, 1.0, 12.0, 33.0 },
        [86] = { 953, 213, 38, 38, -2.0, 12.0, 34.0 },
        [87] = { 2, 262, 51, 38, -1.0, 12.0, 49.0 },
        [88] = { 55, 262, 34, 38, -1.0, 12.0, 32.0 },
        [89] = { 91, 262, 34, 38, -2.0, 12.0, 30.0 },
        [90] = { 127, 262, 28, 38, 0.0, 12.0, 28.0 },
        [91] = { 157, 262, 17, 52, 1.0, 7.0, 18.0 },
        [92] = { 176, 262, 23, 48, -1.0, 8.0, 21.0 },
        [93] = { 201, 262, 17, 52, 0.0, 7.0, 18.0 },
        [94] = { 220, 262, 34, 29, -1.0, 12.0, 33.0 },
        [95] = { 256, 262, 33, 12, 1.0, 47.0, 35.0 },
        [96] = { 291, 262, 16, 15, -2.0, 9.0, 11.0 },
        [97] = { 309, 262, 28, 30, 0.0, 21.0, 28.0 },
        [98] = { 339, 262, 31, 40, 1.0, 11.0, 31.0 },
        [99] = { 372, 262, 29, 30, 0.0, 21.0, 29.0 },
        [100] = { 403, 262, 31, 40, 0.0, 11.0, 31.0 },
        [101] = { 436, 262, 29, 30, 0.0, 21.0, 29.0 },
        [102] = { 467, 262, 20, 39, -2.0, 11.0, 18.0 },
        [103] = { 489, 262, 29, 41, 0.0, 21.0, 29.0 },
        [104] = { 520, 262, 28, 39, 1.0, 11.0, 30.0 },
        [105] = { 550, 262, 13, 39, 0.0, 11.0, 13.0 },
        [106] = { 565, 262, 17, 50, -4.0, 11.0, 13.0 },
        [107] = { 584, 262, 29, 39, 1.0, 11.0, 28.0 },
        [108] = { 615, 262, 11, 39, 1.0, 11.0, 13.0 },
        [109] = { 628, 262, 44, 29, 1.0, 21.0, 45.0 },
        [110] = { 674, 262, 28, 29, 1.0, 21.0, 30.0 },
        [111] = { 704, 262, 29, 30, 0.0, 21.0, 29.0 },
        [112] = { 735, 262, 31, 40, 1.0, 21.0, 31.0 },
        [113] = { 768, 262, 31, 40, 0.0, 21.0, 31.0 },
        [114] = { 801, 262, 20, 29, 1.0, 21.0, 20.0 },
        [115] = { 823, 262, 27, 30, -1.0, 21.0, 26.0 },
        [116] = { 852, 262, 22, 35, -1.0, 15.0, 21.0 },
        [117] = { 876, 262, 29, 30, 0.0, 21.0, 30.0 },
        [118] = { 907, 262, 31, 29, -2.0, 21.0, 27.0 },
        [119] = { 940, 262, 43, 29, -2.0, 21.0, 39.0 },
        [120] = { 985, 262, 31, 29, -2.0, 21.0, 27.0 },
        [121] = { 2, 316, 33, 40, -2.0, 21.0, 29.0 },
        [122] = { 37, 316, 25, 29, -1.0, 21.0, 24.0 },
        [123] = { 64, 316, 20, 52, 2.0, 7.0, 23.0 },
        [124] = { 86, 316, 11, 44, 1.0, 11.0, 13.0 },
        [125] = { 99, 316, 20, 52, 1.0, 7.0, 23.0 },
        [126] = { 121, 316, 30, 14, -1.0, 26.0, 28.0 },
        [183] = { 153, 316, 13, 13, 0.0, 26.0, 12.0 },
        [8212] = { 168, 316, 42, 10, 1.0, 29.0, 44.0 },
        [8230] = { 212, 316, 33, 13, 0.0, 38.0, 33.0 },
        [8364] = { 247, 316, 39, 40, -1.0, 11.0, 38.0 },
    } },
}

local SW, SH = 690, 1206 -- surface size in pixels
local WARM = 3 -- frames drawn before the surface goes on the phone

local function joaat(s: string): number
    return vise.joaat(s)
end

-- The phone's display takes colours as linear light: convert from sRGB.
local function lin(r: number, g: number, b: number): { number }
    local function c(v: number): number
        return math.floor(255 * (v / 255) ^ 2.2 + 0.5)
    end
    return { c(r), c(g), c(b) }
end

local C = {
    bg = lin(11, 15, 13),
    head = lin(14, 92, 56),
    card = lin(26, 33, 30),
    sel = lin(20, 72, 46),
    accent = lin(52, 211, 120),
    text = lin(240, 244, 242),
    muted = lin(150, 162, 156),
    dim = lin(96, 106, 101),
    red = lin(235, 90, 80),
    gold = lin(255, 200, 46),
    head2 = lin(10, 66, 40),
    button = lin(38, 48, 43),
    ink = lin(8, 20, 12),
}
local WHITE = { 255, 255, 255 }
local shown_cash = -1

local atlas: { key: string, hash: number }? = nil
local atlas_tried = false
local rt, rt_was, rt_phone: string?, rt_linked, rt_drawn = -1, -1, nil, false, 0

local function call(name: string, sig: string, ...: any): (boolean, any)
    return pcall(vise.native.call, name, sig, ...)
end

local function load_atlas()
    if atlas_tried or type(vise.gameui) ~= "table" then
        return
    end
    atlas_tried = true
    local ok, key, err = pcall(vise.gameui.picture_load, "vice_sportsbook/atlas.png", "vsb_atlas2")
    if ok and key then
        atlas = { key = tostring(key), hash = joaat("vsb_atlas2") }
    else
        log("phone screen unavailable, font not loaded: " .. tostring(if ok then err else key))
    end
end

local function find_phone(me: string): string?
    local okm, model = call("MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "h->u32", me)
    if not okm then
        return nil
    end
    for _, name in { "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND", "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND" } do
        local ok, e = call(name, "h->h", me)
        if ok and e ~= nil and vise.native.handle_valid(e) then
            local ok2, m = call("ENTITY::GET_ENTITY_MODEL", "h->u32", e)
            if ok2 and m == model then
                return e
            end
        end
    end
    return nil
end

local function screen_detach()
    if rt >= 0 then
        if rt_linked and rt_phone ~= nil and vise.native.handle_valid(rt_phone :: string) and rt_was >= 0 then
            call("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", rt_phone, 0, rt_was)
        end
        call("GRAPHICS::_DEALLOCATE_RENDER_TARGET", "i32->", rt)
    end
    rt, rt_was, rt_phone, rt_linked, rt_drawn = -1, -1, nil, false, 0
end

local function screen_attach(): boolean
    local okp, me = call("PLAYER::PLAYER_PED_ID", "->h")
    if not okp or me == nil then
        return false
    end
    local p = find_phone(me)
    if p == nil then
        return false
    end
    if rt_phone ~= nil and p ~= rt_phone then
        screen_detach()
    end
    if rt < 0 then
        local ok, id = call("GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32,i32,i32,b->i32", SW, SH, 28, false)
        if not ok or type(id) ~= "number" or id < 0 then
            return false
        end
        rt, rt_phone, rt_linked, rt_drawn = id, p, false, 0
        local okw, was = call("HUD::_GET_ENTITY_RENDER_TARGET_ID", "h,i32->i32", p, 0)
        rt_was = if okw and type(was) == "number" then was else -1
    end
    return true
end

local SPRITE_SIG = "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"
local AW, AH = 2048, 1024

local function sprite(x: number, y: number, w: number, h: number, c: { number }, a: number,
    u1: number, v1: number, u2: number, v2: number)
    local at = atlas :: { key: string, hash: number }
    vise.native.call("GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV", SPRITE_SIG, at.key, at.hash,
        (x + w / 2) / SW, (y + h / 2) / SH, w / SW, h / SH, 0, c[1], c[2], c[3],
        math.floor(a * 255 + 0.5), u1, v1, u2, v2)
end

local function rect(x: number, y: number, w: number, h: number, c: { number }, a: number?)
    sprite(x, y, w, h, c, a or 1, 4 / AW, 4 / AH, 12 / AW, 12 / AH)
end

-- circle in the atlas: 128 px at (16, 0)
local function corner(x: number, y: number, r: number, c: { number }, a: number, qx: number, qy: number)
    local u0, v0 = (16 + qx * 64) / AW, (qy * 64) / AH
    sprite(x, y, r, r, c, a, u0, v0, u0 + 64 / AW, v0 + 64 / AH)
end

local function round_rect(x: number, y: number, w: number, h: number, r: number, c: { number }, a: number?)
    local al = a or 1
    r = math.min(r, w / 2, h / 2)
    rect(x + r, y, w - 2 * r, h, c, al)
    rect(x, y + r, r, h - 2 * r, c, al)
    rect(x + w - r, y + r, r, h - 2 * r, c, al)
    corner(x, y, r, c, al, 0, 0)
    corner(x + w - r, y, r, c, al, 1, 0)
    corner(x, y + h - r, r, c, al, 0, 1)
    corner(x + w - r, y + h - r, r, c, al, 1, 1)
end

-- VISE's Luau has no utf8 library.
local function codes(s: string): { number }
    local out = {}
    local i, n = 1, #s
    while i <= n do
        local b = string.byte(s, i)
        if b < 0x80 then
            table.insert(out, b)
            i += 1
        elseif b >= 0xC2 and b <= 0xDF and i < n then
            table.insert(out, (b - 0xC0) * 64 + (string.byte(s, i + 1) - 0x80))
            i += 2
        elseif b >= 0xE0 and b <= 0xEF and i + 1 < n then
            table.insert(out, (b - 0xE0) * 4096 + (string.byte(s, i + 1) - 0x80) * 64 + (string.byte(s, i + 2) - 0x80))
            i += 3
        else
            i += if b >= 0xF0 then 4 else 1
        end
    end
    return out
end

local function text_width(s: string, face: string, size: number): number
    local g = FACES[face].glyphs
    local w = 0
    for _, code in codes(s) do
        local gl = g[code] or g[63]
        w += gl[7]
    end
    return w * size / FONT_PX
end

local function fit(s: string, face: string, size: number, room: number): string
    if text_width(s, face, size) <= room then
        return s
    end
    local cs = codes(s)
    local g = FACES[face].glyphs
    local k = size / FONT_PX
    local limit = room - g[8230][7] * k
    local w, out = 0, {}
    for _, code in cs do
        local gl = g[code] or g[63]
        if w + gl[7] * k > limit then
            break
        end
        w += gl[7] * k
        table.insert(out, code)
    end
    local parts = {}
    for _, code in out do
        if code < 0x80 then
            table.insert(parts, string.char(code))
        elseif code < 0x800 then
            table.insert(parts, string.char(0xC0 + code // 64, 0x80 + code % 64))
        else
            table.insert(parts, string.char(0xE0 + code // 4096, 0x80 + (code // 64) % 64, 0x80 + code % 64))
        end
    end
    return table.concat(parts) .. "…"
end

local function text(x: number, y: number, s: string, face: string, size: number, c: { number }, align: string?)
    local f = FACES[face]
    local k = size / FONT_PX
    local w = text_width(s, face, size)
    local pen = if align == "right" then x - w elseif align == "center" then x - w / 2 else x
    for _, code in codes(s) do
        local g = f.glyphs[code] or f.glyphs[63]
        if g[3] > 0 then
            sprite(pen + g[5] * k, y + g[6] * k, g[3] * k, g[4] * k, c, 1, g[1] / AW, g[2] / AH,
                (g[1] + g[3]) / AW, (g[2] + g[4]) / AH)
        end
        pen += g[7] * k
    end
end

-- ---------------------------------------------------------------- the app --
-- Matches (sport bar, live and upcoming, odds on every card), the bet slip,
-- My bets (open bets) and History (finished ones).

local SPORT_TABS = { "Football", "Gridiron", "Basketball", "Tennis", "Racing", "Cricket" }

local ui = {
    open = false,
    view = "home" :: "home" | "slip" | "bets" | "history",
    sport = 1,
    home_sel = 1, -- 0 = sport bar, then the match cards, then My bets
    home_col = 1, -- the odds button on the selected card
    bets_sel = 1,
    hist_sel = 1,
    s = 1, -- the slip's sport and match
    k = 0,
    market = 1,
    pick = 1,
    stake = 3,
    focus = 3, -- slip: 1 market, 2 pick, 3 stake, 4 place
    flash = nil :: string?,
    flash_good = false,
    scroll = 0.0,
    ignore_until = 0.0, -- the press that opened the app is not one in it
    placed = false, -- the slip's bet went in: no second one until something changes
    next_bet_at = 0.0,
    cancel_id = 0, -- bet waiting for a second A to be cancelled
    cancel_until = 0.0,
}

local function ui_open(view: ("home" | "slip" | "bets" | "history")?)
    ui.open = true
    ui.ignore_until = vise.time.clock() + 0.25
    ui.view = view or "home"
    ui.flash = nil
    ui.scroll = 0
end

local function ui_close()
    ui.open = false
end

local function open_bets(): { Bet } -- newest first
    local open = {}
    for i = #state.bets, 1, -1 do
        local b = state.bets[i]
        if b.state == 0 and SPORTS[b.sport] ~= nil then
            table.insert(open, b)
        end
    end
    return open
end

-- Settled bets grouped by match, newest first.
type HistMatch = { s: number, k: number, bets: { Bet }, staked: number, back: number, at: number }
local function history(): { HistMatch }
    local by: { [number]: HistMatch } = {}
    local list: { HistMatch } = {}
    for _, b in state.bets do
        if b.state ~= 0 and SPORTS[b.sport] ~= nil then
            local key = b.sport * 100000000 + b.match
            local h = by[key]
            if h == nil then
                h = { s = b.sport, k = b.match, bets = {}, staked = 0, back = 0, at = 0 }
                by[key] = h
                table.insert(list, h)
            end
            table.insert(h.bets, b)
            h.staked += b.stake
            h.back += if b.state == 1 then b.payout else 0
            h.at = math.max(h.at, b.id)
        end
    end
    table.sort(list, function(a, b)
        return a.at > b.at
    end)
    return list
end

-- input -----------------------------------------------------------------------

local function pressed(key: string, pad: string): boolean
    return vise.input.just_pressed(key) or vise.input.pad_just_pressed(pad)
end

local function open_slip(s: number, k: number, market: number, pick: number)
    ui.view, ui.s, ui.k, ui.market, ui.pick, ui.focus, ui.flash, ui.scroll = "slip", s, k, market, pick, 3, nil, 0
    ui.placed = false
end

local function favourite(m: Match): number
    local best, at = math.huge, 1
    for i, o in m.markets[1].odds do
        if o < best then
            best, at = o, i
        end
    end
    return at
end

local function ui_input()
    if vise.time.clock() < ui.ignore_until then
        return
    end
    local up, down = pressed("UP", "DPAD_UP"), pressed("DOWN", "DPAD_DOWN")
    local left, right = pressed("LEFT", "DPAD_LEFT"), pressed("RIGHT", "DPAD_RIGHT")
    local accept = pressed("ENTER", "A")
    -- Back: Backspace, Ctrl (the phone's own back key on keyboard) or B
    local back = pressed("BACKSPACE", "B") or vise.input.just_pressed("CONTROL")
    local tab_l, tab_r = pressed("Q", "LB"), pressed("E", "RB")

    if tab_l or tab_r then
        local order = { "home", "bets", "history" }
        local cur = if ui.view == "bets" then 2 elseif ui.view == "history" then 3 else 1
        cur = (cur - 1 + (if tab_r then 1 else -1)) % 3 + 1
        ui.view = order[cur] :: any
        ui.scroll, ui.flash, ui.cancel_id = 0, nil, 0
        return
    end

    if ui.view == "home" then
        local cards = #upcoming(ui.sport)
        ui.home_sel = math.min(ui.home_sel, cards + 1)
        if up then
            ui.home_sel = math.max(0, ui.home_sel - 1)
        elseif down then
            ui.home_sel = math.min(cards + 1, ui.home_sel + 1)
        elseif left or right then
            local d = if left then -1 else 1
            if ui.home_sel == 0 then
                ui.sport = (ui.sport - 1 + d) % #SPORTS + 1
                ui.home_col, ui.scroll = 1, 0
            else
                ui.home_col = math.clamp(ui.home_col + d, 1, 3)
            end
        elseif accept then
            if ui.home_sel == 0 then
                ui.home_sel = 1
            elseif ui.home_sel <= cards then
                local k = upcoming(ui.sport)[ui.home_sel]
                if k == nil then
                    return
                end
                local m = match(ui.sport, k)
                local pick = if SPORTS[ui.sport].race then favourite(m)
                    else math.clamp(ui.home_col, 1, #m.markets[1].odds)
                open_slip(ui.sport, k, 1, pick)
            else
                ui.view, ui.scroll = "bets", 0
            end
        elseif back then
            ui_close()
        end

    elseif ui.view == "slip" then
        local m = match(ui.s, ui.k)
        local open = not started(m)
        local picks = #m.markets[ui.market].odds
        local grid = picks > 3
        if up then
            if ui.focus == 2 and grid and ui.pick > 2 then
                ui.pick -= 2
            else
                ui.focus = math.max(1, ui.focus - 1)
            end
        elseif down then
            if ui.focus == 2 and grid and ui.pick + 2 <= picks then
                ui.pick += 2
            else
                ui.focus = math.min(if open then 4 else 3, ui.focus + 1)
            end
        elseif left or right then
            local d = if left then -1 else 1
            if ui.focus == 1 then
                ui.market = math.clamp(ui.market + d, 1, #m.markets)
                ui.pick = math.clamp(ui.pick, 1, #m.markets[ui.market].odds)
            elseif ui.focus == 2 then
                ui.pick = math.clamp(ui.pick + d, 1, picks)
            elseif ui.focus == 3 then
                ui.stake = math.clamp(ui.stake + d, 1, #STAKES)
            end
            ui.flash = nil
            ui.placed = false
        elseif accept then
            if ui.focus == 4 and open and ui.placed then
                ui.view, ui.scroll, ui.bets_sel = "bets", 0, 1
            elseif ui.focus == 4 and open and vise.time.clock() >= ui.next_bet_at then
                ui.next_bet_at = vise.time.clock() + 1.0
                local ok, msg = place_bet(ui.s, ui.k, ui.market, ui.pick, STAKES[ui.stake])
                ui.flash, ui.flash_good = msg, ok
                if ok then
                    ui.placed = true
                    notify(msg, true)
                end
            elseif ui.focus < 4 then
                ui.focus += 1
            end
        elseif back then
            ui.view, ui.scroll = "home", 0
        end

    elseif ui.view == "bets" then
        local list = open_bets()
        local n = #list
        if up or down then
            ui.bets_sel = math.clamp(ui.bets_sel + (if up then -1 else 1), 1, math.max(1, n))
            ui.cancel_id = 0
        elseif accept and n > 0 then
            local b = list[math.clamp(ui.bets_sel, 1, n)]
            if not started(match(b.sport, b.match)) then
                if ui.cancel_id == b.id and vise.time.clock() < ui.cancel_until then
                    ui.cancel_id = 0
                    local ok, msg = cancel_bet(b.id)
                    notify(msg, ok)
                else
                    ui.cancel_id, ui.cancel_until = b.id, vise.time.clock() + 3
                end
            end
        elseif back then
            ui.view, ui.scroll, ui.cancel_id = "home", 0, 0
        end

    else -- history
        local n = #history()
        if up or down then
            ui.hist_sel = math.clamp(ui.hist_sel + (if up then -1 else 1), 1, n + 1)
        elseif back then
            ui.view, ui.scroll = "home", 0
        end
    end
end

-- drawing ---------------------------------------------------------------------

local BOTTOM = 1116

local function cell_sprite(cell: { number }, x: number, y: number, size: number)
    sprite(x, y, size, size, WHITE, 1, cell[1] / AW, cell[2] / AH, (cell[1] + 120) / AW, (cell[2] + 120) / AH)
end

local function logo(side: Side, x: number, y: number, size: number)
    if side.cell ~= nil then
        cell_sprite(side.cell :: { number }, x, y, size)
    end
end

local function sport_icon(s: number, x: number, y: number, size: number)
    cell_sprite(SPORTS[s].icon, x, y, size)
end

local function pill(x: number, y: number, label: string, fill: { number }, ink: { number }, size: number?): number
    local s = size or 20
    local w = text_width(label, "bold", s) + 28
    round_rect(x, y, w, s + 16, (s + 16) / 2, fill)
    text(x + 14, y + 6, label, "bold", s, ink)
    return w
end

local function pill_width(label: string, size: number): number
    return text_width(label, "bold", size) + 28
end

local function header()
    rect(0, 0, SW, SH, C.bg)
    rect(0, 0, SW, 200, C.head)
    sport_icon(1, 40, 70, 64)
    text(122, 70, "SPORTSBOOK", "bold", 44, C.text)
    text(124, 126, "Vice City · Leonida", "regular", 24, C.accent)
    local cash = if shown_cash >= 0 then money(shown_cash) else "—"
    local w = text_width(cash, "bold", 28) + 40
    round_rect(SW - 36 - w, 82, w, 52, 26, C.bg)
    text(SW - 36 - w / 2, 92, cash, "bold", 28, C.gold, "center")
    rect(0, 200, SW, 70, C.head2)
    local tabs = {
        { "Matches", ui.view == "home" or ui.view == "slip" },
        { "My bets", ui.view == "bets" },
        { "History", ui.view == "history" },
    }
    for i, tab in tabs do
        local cx = SW / 6 + (i - 1) * SW / 3
        text(cx, 218, tab[1], "bold", 28, if tab[2] then C.text else C.muted, "center")
        if tab[2] then
            rect(cx - 70, 262, 140, 6, C.accent)
        end
    end
end

local function footer(hint: string)
    rect(0, 1130, SW, 76, C.head2)
    text(SW / 2, 1150, hint, "regular", 22, C.muted, "center")
end

-- Places blocks of the given heights between `top` and BOTTOM, keeping block
-- `sel` in view. Returns the y of each block, or nil when it is out of view.
local function layout(top: number, heights: { number }, sel: number): { number? }
    local ys = {}
    local y = 0
    for i, h in heights do
        ys[i] = y
        y += h
    end
    local room = BOTTOM - top
    if sel >= 1 and sel <= #heights then
        local s_top, s_bot = ys[sel], ys[sel] + heights[sel]
        if sel > 1 and heights[sel - 1] == 64 then
            s_top = ys[sel - 1] -- keep the section title above the card in view
        end
        if s_bot <= room then
            ui.scroll = 0
        elseif s_top < ui.scroll then
            ui.scroll = s_top
        elseif s_bot > ui.scroll + room then
            ui.scroll = s_bot - room
        end
    else
        ui.scroll = 0
    end
    local out: { number? } = {}
    for i, h in heights do
        local t = top + ys[i] - ui.scroll
        out[i] = if t >= top - 1 and t + h <= BOTTOM + 1 then t else nil
    end
    return out
end

local function section(y: number, label: string)
    text(36, y + 20, label, "bold", 24, C.accent)
end

local function sport_bar(y: number)
    local focused = ui.view == "home" and ui.home_sel == 0
    if focused then
        round_rect(14, y - 4, SW - 28, 100, 24, C.accent)
    end
    round_rect(18, y, SW - 36, 92, 20, C.card)
    local w = (SW - 48) / #SPORTS
    for s = 1, #SPORTS do
        local x = 24 + (s - 1) * w
        if s == ui.sport then
            round_rect(x + 2, y + 6, w - 4, 80, 16, C.sel)
        end
        sport_icon(s, x + w / 2 - 22, y + 10, 44)
        text(x + w / 2, y + 58, fit(SPORT_TABS[s], "bold", 17, w - 8), "bold", 17,
            if s == ui.sport then C.text else C.muted, "center")
    end
end

local function live_status(m: Match): string
    local _, _, st = SPORTS[m.sport].live(m, progress(m))
    return st
end

local function duel_live_card(y: number, m: Match)
    local sp = SPORTS[m.sport]
    local hs, as_, st = sp.live(m, progress(m))
    round_rect(24, y, SW - 48, 168, 24, C.card)
    local pw = pill(44, y + 18, "LIVE", C.red, C.text, 18)
    text(44 + pw + 14, y + 22, st, "bold", 24, C.red)
    text(SW - 48, y + 22, fit(sp.league, "regular", 20, 220), "regular", 20, C.dim, "right")
    logo(m.home, 44, y + 66, 40)
    text(98, y + 68, fit(m.home.name, "bold", 28, 330), "bold", 28, C.text)
    text(SW - 56, y + 66, hs, "bold", 32, C.text, "right")
    logo(m.away, 44, y + 114, 40)
    text(98, y + 116, fit(m.away.name, "bold", 28, 330), "bold", 28, C.text)
    text(SW - 56, y + 114, as_, "bold", 32, C.text, "right")
end

local function race_live_card(y: number, m: Match)
    local field = m.field :: { Side }
    local order = race_order(m, progress(m))
    round_rect(24, y, SW - 48, 214, 24, C.card)
    local pw = pill(44, y + 18, "LIVE", C.red, C.text, 18)
    text(44 + pw + 14, y + 22, "Race " .. race_no(m) .. " · " .. live_status(m), "bold", 24, C.red)
    for p = 1, 3 do
        local h = field[order[p]]
        local ry = y + 66 + (p - 1) * 48
        text(48, ry + 4, tostring(p), "bold", 28, if p == 1 then C.gold else C.muted)
        logo(h, 82, ry, 40)
        text(134, ry + 4, h.name, "bold", 28, C.text)
    end
end

local function duel_card(y: number, m: Match, selected: boolean)
    local sp = SPORTS[m.sport]
    if selected then
        round_rect(20, y - 4, SW - 40, 248, 28, C.accent)
    end
    round_rect(24, y, SW - 48, 240, 24, C.card)
    text(44, y + 18, string.upper(sp.league), "bold", 18, C.dim)
    text(SW - 48, y + 16, when_text(m.kickoff), "regular", 22, C.muted, "right")
    logo(m.home, 44, y + 54, 42)
    text(100, y + 58, fit(m.home.name, "bold", 28, SW - 160), "bold", 28, C.text)
    logo(m.away, 44, y + 104, 42)
    text(100, y + 108, fit(m.away.name, "bold", 28, SW - 160), "bold", 28, C.text)
    local odds = m.markets[1].odds
    local n = #odds
    local labels = if n == 3 then { "1", "X", "2" } else { "1", "2" }
    local bw = (SW - 48 - 40 - (n - 1) * 12) / n
    local col = math.clamp(ui.home_col, 1, n)
    for i = 1, n do
        local bx = 44 + (i - 1) * (bw + 12)
        local on = selected and col == i
        round_rect(bx, y + 162, bw, 60, 14, if on then C.accent else C.button)
        text(bx + 18, y + 177, labels[i], "bold", 24, if on then C.ink else C.muted)
        text(bx + bw - 18, y + 174, odds_text(odds[i]), "bold", 28, if on then C.ink else C.gold, "right")
    end
end

local function race_card(y: number, m: Match, selected: boolean)
    local field = m.field :: { Side }
    if selected then
        round_rect(20, y - 4, SW - 40, 248, 28, C.accent)
    end
    round_rect(24, y, SW - 48, 240, 24, C.card)
    text(44, y + 18, "VICE CITY DOWNS · RACE " .. race_no(m), "bold", 18, C.dim)
    text(SW - 48, y + 16, when_text(m.kickoff), "regular", 22, C.muted, "right")
    -- the three favourites
    local idx = {}
    for i = 1, #field do
        idx[i] = i
    end
    local win = m.markets[1].odds
    table.sort(idx, function(a, b)
        return win[a] < win[b]
    end)
    for p = 1, 3 do
        local i = idx[p]
        local ry = y + 50 + (p - 1) * 46
        logo(field[i], 44, ry, 40)
        text(98, ry + 4, field[i].name, "bold", 28, C.text)
        text(SW - 56, ry + 2, odds_text(win[i]), "bold", 28, C.gold, "right")
    end
    text(44, y + 196, string.format("%d runners · A to see all and bet", #field), "regular", 22, C.muted)
end

local function loading_card(y: number, h: number, selected: boolean)
    if selected then
        round_rect(20, y - 4, SW - 40, h + 8, 28, C.accent)
    end
    round_rect(24, y, SW - 48, h, 24, C.card)
    text(SW / 2, y + h / 2 - 16, "Loading odds…", "regular", 26, C.dim, "center")
end

local function list_button(y: number, label: string, detail: string, selected: boolean)
    if selected then
        round_rect(20, y - 4, SW - 40, 104, 26, C.accent)
    end
    round_rect(24, y, SW - 48, 96, 22, C.card)
    text(48, y + 28, label, "bold", 30, C.text)
    text(SW - 52, y + 30, detail, "bold", 26, C.muted, "right")
end

local function paint_home()
    header()
    sport_bar(284)
    local s = ui.sport
    local sp = SPORTS[s]
    local heights: { number } = {}
    local draws: { (number) -> () } = {}
    local sel_block = 0
    local function add(h: number, draw: (number) -> ())
        table.insert(heights, h)
        table.insert(draws, draw)
    end
    local live_list = live(s)
    if #live_list > 0 then
        add(64, function(y)
            section(y, "LIVE NOW")
        end)
        for _, k in live_list do
            local m = match(s, k)
            if sp.race then
                add(232, function(y)
                    race_live_card(y, m)
                end)
            else
                add(186, function(y)
                    duel_live_card(y, m)
                end)
            end
        end
    end
    add(64, function(y)
        section(y, "UPCOMING · " .. string.upper(sp.name))
    end)
    local up_list = upcoming(s)
    if #up_list == 0 then
        add(120, function(y)
            text(SW / 2, y + 30, "No fixtures in the next " .. LOOKAHEAD .. " days", "bold", 28, C.muted, "center")
            text(SW / 2, y + 72, "Try another sport.", "regular", 24, C.dim, "center")
        end)
    end
    for n, k in up_list do
        local m = try_match(s, k)
        local selected = ui.home_sel == n
        add(262, function(y)
            if m == nil then
                loading_card(y, 240, selected)
            elseif sp.race then
                race_card(y, m, selected)
            else
                duel_card(y, m, selected)
            end
        end)
        if selected then
            sel_block = #heights
        end
    end
    local bets_at = #up_list + 1
    add(120, function(y)
        list_button(y + 12, "My bets", tostring(open_count()) .. " open", ui.home_sel == bets_at)
    end)
    if ui.home_sel == bets_at then
        sel_block = #heights
    end
    local ys = layout(392, heights, sel_block)
    for i, draw in draws do
        local y = ys[i]
        if y ~= nil then
            draw(y :: number)
        end
    end
    if ui.home_sel == 0 then
        footer("Left/Right sport   ·   Down matches   ·   LB/RB tabs   ·   B close")
    elseif sp.race then
        footer("A see runners and bet   ·   Up sports   ·   LB/RB tabs   ·   B close")
    else
        footer("Left/Right pick odds   ·   A bet slip   ·   Up sports   ·   B close")
    end
end

local function paint_slip()
    header()
    local m = match(ui.s, ui.k)
    local sp = SPORTS[ui.s]
    local open = not started(m)
    local y = 286

    -- the fixture
    if sp.race then
        round_rect(24, y, SW - 48, 150, 24, C.card)
        sport_icon(ui.s, 44, y + 22, 72)
        text(136, y + 24, "Race " .. race_no(m), "bold", 36, C.text)
        text(136, y + 72, sp.league .. " · " .. #(m.field :: { Side }) .. " runners", "regular", 24, C.muted)
        text(SW - 48, y + 112, if open then when_text(m.kickoff) else "Race closed",
            "regular", 22, if open then C.muted else C.red, "right")
        y += 162
    else
        round_rect(24, y, SW - 48, 230, 24, C.card)
        logo(m.home, 84, y + 18, 110)
        logo(m.away, SW - 84 - 110, y + 18, 110)
        text(SW / 2, y + 52, "VS", "bold", 40, C.dim, "center")
        text(139, y + 140, fit(m.home.short, "bold", 28, 230), "bold", 28, C.text, "center")
        text(SW - 139, y + 140, fit(m.away.short, "bold", 28, 230), "bold", 28, C.text, "center")
        text(SW / 2, y + 186, if open then sp.league .. " · " .. when_text(m.kickoff)
            else "Betting closed", "regular", 22, if open then C.muted else C.red, "center")
        y += 242
    end

    local function focus_box(by: number, h: number, n: number)
        if ui.focus == n then
            round_rect(20, by - 4, SW - 40, h + 8, 22, C.accent)
            round_rect(24, by, SW - 48, h, 18, C.bg)
        end
    end

    -- markets
    focus_box(y, 84, 1)
    local nm = #m.markets
    local tw = (SW - 48 - 36 - (nm - 1) * 8) / nm
    for i = 1, nm do
        local x = 42 + (i - 1) * (tw + 8)
        local on = ui.market == i
        round_rect(x, y + 12, tw, 60, 30, if on then C.head else C.button)
        text(x + tw / 2, y + 28, fit(m.markets[i].name, "bold", 24, tw - 16), "bold", 24,
            if on then C.text else C.muted, "center")
    end
    y += 96

    -- picks
    local mk = m.markets[ui.market]
    local n = #mk.odds
    ui.pick = math.clamp(ui.pick, 1, n)
    if n <= 3 then
        focus_box(y, 120, 2)
        local bw = (SW - 48 - 36 - (n - 1) * 12) / n
        for i = 1, n do
            local x = 42 + (i - 1) * (bw + 12)
            local on = ui.pick == i
            round_rect(x, y + 12, bw, 96, 16, if on then C.accent else C.button)
            text(x + bw / 2, y + 24, fit(mk.labels[i], "bold", 24, bw - 16), "bold", 24,
                if on then C.ink else C.muted, "center")
            text(x + bw / 2, y + 60, odds_text(mk.odds[i]), "bold", 32, if on then C.ink else C.gold, "center")
        end
        y += 132
    else
        local rows = math.ceil(n / 2)
        focus_box(y, rows * 66 + 18, 2)
        local cw = (SW - 84 - 12) / 2
        local field = m.field :: { Side }
        for i = 1, n do
            local x = 42 + ((i - 1) % 2) * (cw + 12)
            local cy = y + 12 + ((i - 1) // 2) * 66
            local on = ui.pick == i
            round_rect(x, cy, cw, 58, 14, if on then C.accent else C.button)
            logo(field[i], x + 8, cy + 9, 40)
            text(x + 54, cy + 16, fit(mk.labels[i], "bold", 20, cw - 128), "bold", 20, if on then C.ink else C.text)
            text(x + cw - 12, cy + 14, odds_text(mk.odds[i]), "bold", 24, if on then C.ink else C.gold, "right")
        end
        y += rows * 66 + 30
    end

    -- stake
    focus_box(y, 84, 3)
    round_rect(42, y + 12, SW - 84, 60, 16, C.button)
    text(62, y + 26, "Stake", "bold", 26, C.muted)
    local st = STAKES[ui.stake]
    text(SW - 62, y + 24, "<  " .. money(st) .. "  >", "bold", 28, C.text, "right")
    y += 96

    local ret = math.floor(st * mk.odds[ui.pick] / 100)
    text(42, y + 8, "Potential return", "regular", 26, C.muted)
    text(SW - 42, y + 2, money(ret), "bold", 36, C.accent, "right")
    y += 58

    if open then
        if ui.focus == 4 then
            round_rect(20, y - 4, SW - 40, 108, 30, C.text)
        end
        if ui.placed then
            round_rect(24, y, SW - 48, 100, 28, C.button)
            text(SW / 2, y + 28, "Bet placed - view in My bets", "bold", 30, C.accent, "center")
        else
            round_rect(24, y, SW - 48, 100, 28, if state.loaded then C.accent else C.button)
            text(SW / 2, y + 26, "Place bet  " .. money(st), "bold", 34, C.ink, "center")
        end
        y += 106
    end
    if ui.flash ~= nil and y < 1100 then
        text(SW / 2, y, fit(ui.flash :: string, "bold", 22, SW - 60), "bold", 22,
            if ui.flash_good then C.accent else C.red, "center")
    end
    footer("Up/Down move   ·   Left/Right change   ·   A confirm   ·   Ctrl/B back")
end

local function bet_logos(m: Match, b: Bet, x: number, y: number)
    if SPORTS[m.sport].race then
        logo((m.field :: { Side })[b.pick], x, y, 40)
        sport_icon(m.sport, x + 48, y, 40)
    else
        logo(m.home, x, y, 40)
        logo(m.away, x + 48, y, 40)
    end
end

local function paint_bets()
    header()
    local list = open_bets()
    if #list == 0 then
        text(SW / 2, 520, "No open bets", "bold", 34, C.muted, "center")
        text(SW / 2, 574, "Pick a match on the Matches tab.", "regular", 26, C.dim, "center")
        text(SW / 2, 614, "Finished bets are under History.", "regular", 26, C.dim, "center")
        footer("LB/RB tabs   ·   B back")
        return
    end
    ui.bets_sel = math.clamp(ui.bets_sel, 1, #list)
    local heights = {}
    for i = 1, #list do
        heights[i] = 190
    end
    local ys = layout(286, heights, ui.bets_sel)
    for i, b in list do
        local y = ys[i]
        if y ~= nil then
            local yy = y :: number
            local m = match(b.sport, b.match)
            local sp = SPORTS[b.sport]
            if i == ui.bets_sel then
                round_rect(20, yy - 4, SW - 40, 182, 26, C.accent)
            end
            round_rect(24, yy, SW - 48, 174, 22, C.card)
            bet_logos(m, b, 44, yy + 20)
            text(148, yy + 16, fixture_name(m), "bold", 28, C.text)
            text(148, yy + 52, fit(sp.name .. " · " .. m.markets[b.market].name, "regular", 20, 300), "regular", 20,
                C.dim)
            local live_now = started(m)
            local status = if live_now then "LIVE" else "OPEN"
            pill(SW - 44 - pill_width(status, 20), yy + 20, status, if live_now then C.red else C.button, C.text, 20)
            text(44, yy + 90, fit(pick_label(m, b.market, b.pick) .. "  @ " .. odds_text(b.odds), "bold", 26, 400),
                "bold", 26, C.gold)
            text(SW - 44, yy + 90, money(b.stake), "bold", 26, C.text, "right")
            local line
            if not live_now then
                line = when_text(m.kickoff)
            elseif sp.race then
                local place = 0
                for p, idx in race_order(m, progress(m)) do
                    if idx == b.pick then
                        place = p
                    end
                end
                line = string.format("%s · running %d of %d", live_status(m), place, RUNNERS)
            else
                local hs, as_, st = sp.live(m, progress(m))
                line = if sp.id == "tennis" or sp.id == "cricket" then st
                    else string.format("%s - %s  %s", hs, as_, st)
            end
            text(44, yy + 132, fit(line, "regular", 22, 330), "regular", 22, C.muted)
            if i == ui.bets_sel and not live_now then
                local asking = ui.cancel_id == b.id and vise.time.clock() < ui.cancel_until
                text(SW - 44, yy + 130, if asking then "Press A again to cancel" else "A: cancel bet", "bold", 22,
                    if asking then C.red else C.muted, "right")
            else
                text(SW - 44, yy + 130, "Returns " .. money(math.floor(b.stake * b.odds / 100)), "regular", 22,
                    C.muted, "right")
            end
        end
    end
    footer("Up/Down scroll   ·   A cancel (before start)   ·   B back")
end

local function paint_history()
    header()
    local list = history()
    local open_staked = 0
    for _, b in state.bets do
        if b.state == 0 then
            open_staked += b.stake
        end
    end
    local staked = math.max(0, state.wagered - open_staked)
    local net = state.returned - staked
    local heights = { 170 }
    for i = 1, #list do
        heights[i + 1] = 196
    end
    ui.hist_sel = math.clamp(ui.hist_sel, 1, #list + 1)
    local ys = layout(286, heights, ui.hist_sel)
    if ys[1] ~= nil then
        local y = ys[1] :: number
        round_rect(24, y, SW - 48, 152, 24, C.card)
        local cols = {
            { "Staked", money(staked), C.text },
            { "Won", money(state.returned), C.gold },
            { "Profit", (if net >= 0 then "+" else "-") .. money(math.abs(net)), if net >= 0 then C.accent else C.red },
        }
        for i, c in cols do
            local cx = 24 + (SW - 48) * (i - 0.5) / 3
            text(cx, y + 30, c[1], "regular", 24, C.muted, "center")
            text(cx, y + 74, c[2], "bold", 32, c[3], "center")
        end
    end
    if #list == 0 then
        text(SW / 2, 560, "No finished bets yet", "bold", 32, C.muted, "center")
        text(SW / 2, 612, "Settled bets show up here.", "regular", 26, C.dim, "center")
    end
    for i, h in list do
        local y = ys[i + 1]
        if y ~= nil then
            local yy = y :: number
            local m = match(h.s, h.k)
            local sp = SPORTS[h.s]
            if ui.hist_sel == i + 1 then
                round_rect(20, yy - 4, SW - 40, 188, 26, C.accent)
            end
            round_rect(24, yy, SW - 48, 180, 22, C.card)
            sport_icon(h.s, 44, yy + 12, 28)
            text(80, yy + 16, string.upper(sp.name) .. " · " .. (if sp.race then "RACE " .. (h.k % 10 + 1) else "FULL TIME"),
                "bold", 20, C.dim)
            local result = h.back - h.staked
            local won = result >= 0
            local label = if won then "WON" else "LOST"
            pill(SW - 44 - pill_width(label, 18), yy + 12, label, if won then C.accent else C.red,
                if won then C.ink else C.text, 18)
            if sp.race then
                local winner = (m.field :: { Side })[m.res.order[1]]
                logo(winner, 44, yy + 56, 44)
                text(100, yy + 62, "Won by " .. winner.name, "bold", 28, C.text)
            else
                logo(m.home, 44, yy + 56, 44)
                text(100, yy + 62, fit(m.home.short, "bold", 26, 150), "bold", 26, C.text)
                text(SW / 2, yy + 60, fit(sp.final(m), "bold", 28, 190), "bold", 28, C.text, "center")
                text(SW - 100, yy + 62, fit(m.away.short, "bold", 26, 150), "bold", 26, C.text, "right")
                logo(m.away, SW - 88, yy + 56, 44)
            end
            local picks: { string } = {}
            local seen: { [string]: number } = {}
            for _, b in h.bets do
                local key = pick_label(m, b.market, b.pick) .. " @" .. odds_text(b.odds)
                if seen[key] == nil then
                    table.insert(picks, key)
                    seen[key] = 1
                else
                    seen[key] += 1
                end
            end
            local parts: { string } = {}
            for _, key in picks do
                table.insert(parts, if seen[key] > 1 then key .. " x" .. tostring(seen[key]) else key)
            end
            text(44, yy + 126, fit(table.concat(parts, ", "), "regular", 24, SW - 280), "regular", 24, C.gold)
            text(SW - 44, yy + 120, (if won then "+" else "-") .. money(math.abs(result)), "bold", 30,
                if won then C.accent else C.red, "right")
        end
    end
    footer("Up/Down scroll   ·   LB/RB tabs   ·   B back")
end

local function paint()
    if ui.view == "slip" then
        paint_slip()
    elseif ui.view == "bets" then
        paint_bets()
    elseif ui.view == "history" then
        paint_history()
    else
        paint_home()
    end
end

-- Draws one frame onto the phone. False when there is no phone to draw on.
local function screen_frame(): boolean
    load_atlas()
    if atlas == nil or not screen_attach() then
        return false
    end
    call("HUD::SET_TEXT_RENDER_ID", "i32->", rt)
    local ok, err = pcall(paint)
    call("HUD::SET_TEXT_RENDER_ID", "i32->", 0)
    if not ok then
        log("phone screen: " .. tostring(err))
        return false
    end
    rt_drawn += 1
    if not rt_linked and rt_drawn >= WARM then
        call("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", rt_phone, 0, rt)
        rt_linked = true
    end
    return true
end

-- While the app is open, the phone's own menu buttons are switched off so the
-- home grid underneath does not move or close; the app reads the keys itself.
local MENU_ACTIONS: { number } = {
    0x911CB09E, 0x0DC15ADD, 0x6319DB71, -- up
    0x4403F97F, 0xB1DA5574, 0x05CA7C52, -- down
    0xAD7FCC5B, 0x1AF81D9E, 0xA65EBAB4, -- left
    0x65F9EC5B, 0x82A9B758, 0xDEB34313, -- right
    0x43DBF61F, 0x37933367, 0xC7B5340A, -- accept
    0x308588E6, 0x22A3B800, 0x156F7119, -- back
    0xCBD5B26E, 0xE624C062, 0xE885EF16, -- tab left
    0x110AD1D2, 0x91E9231C, 0x17BEC168, -- tab right
}
local function block_phone_buttons()
    for _, h in MENU_ACTIONS do
        call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, h, false)
    end
end


-- ------------------------------------------------------------------ tick --

local tile_id: number? = nil
local tile_retry = 0.0
local refresh = 0.0
local settle_timer = 0.0
local phone_was_open = false
local no_phone = 0.0
local block_until = 0.0

cash_ok = vise.native.available() and vise.native.resolve("VISE::_ADD_CASH") ~= nil
if not cash_ok then
    log("VISE::_ADD_CASH is unavailable on this build; betting is disabled")
end

-- Register the phone tile as early as possible: VISE pages extra apps in
-- registration order, and page 1 is the one that is always reachable.
local function register_tile()
    if tile_id ~= nil or type(vise.gameui) ~= "table" then
        return
    end
    local ok, id, err = pcall(GameUI.phone.app, {
        id = "vice_sportsbook",
        label = "Sportsbook",
        icon_path = "vice_sportsbook/icon.png",
        on_open = function()
            ui_open("home")
        end,
    })
    if ok and type(id) == "number" then
        tile_id = id
        log("phone tile registered (id " .. string.format("0x%X", id) .. ")")
    else
        log("phone tile not yet: " .. tostring(if ok then err else id))
    end
end

register_tile()

-- VISE 0.9.1's Next Page tile moves two pages per press, so with an even page
-- count only the odd pages can be reached. With an odd count, stepping by two
-- still visits every page (1 -> 3 -> 5 -> 2 -> 4). When the count is even we
-- add a second tile, "Bets", to make it odd, and take it away again when it
-- is no longer needed.
local bets_tile: number? = nil
local parity_wait = 3.0
local parity_changes = 0

local function balance_pages(dt: number)
    if tile_id == nil or parity_changes >= 6 or type(vise.gameui) ~= "table" then
        return
    end
    parity_wait -= dt
    if parity_wait > 0 or not vise.gameui.phone.is_open() then
        return
    end
    parity_wait = 3.0
    local st = vise.gameui.phone.home_status()
    if type(st) ~= "table" then
        return
    end
    if st.overflow_mode ~= "pager" or st.page_count < 2 or st.page_count % 2 == 1 then
        return
    end
    parity_changes += 1
    if bets_tile ~= nil then
        GameUI.phone.remove("app", bets_tile)
        bets_tile = nil
        log(string.format("removed the Bets tile (%d pages, even)", st.page_count))
    else
        local ok, id = pcall(GameUI.phone.app, {
            id = "vice_sportsbook_bets",
            label = "Bets",
            icon_path = "vice_sportsbook/icon.png",
            on_open = function()
                ui_open("bets")
            end,
        })
        if ok and type(id) == "number" then
            bets_tile = id
            log(string.format("added the Bets tile so every page can be reached (%d pages, even)", st.page_count))
        end
    end
    parity_wait = 6.0 -- let the grid lay out again before the next look
end

vise.on_tick(function(dt: number)
    GameUI.update()

    -- story save: load our data whenever a save is loaded
    if type(vise.gameui) == "table" then
        local gen, payload, reason = vise.gameui.save_get(SAVE_NAME)
        if type(gen) == "number" and gen ~= save_gen and reason ~= "not_read" then
            save_gen = gen
            decode(payload)
            table.clear(cache)
            state.loaded = true
            log(string.format("season loaded (generation %d, %d bets)", gen, #state.bets))
        end
    end

    -- phone tile (retry if the early registration at load did not take)
    if tile_id == nil then
        tile_retry -= dt
        if tile_retry <= 0 then
            tile_retry = 10
            register_tile()
        end
    end

    if not state.loaded then
        return
    end

    balance_pages(dt)

    -- the game's calendar drives the fixtures
    read_clock()
    if not clock_ok then
        now = state.t / 5 -- no clock: count play time instead (5 s per game minute)
    end
    build_budget = 1
    state.t += dt
    settle_timer -= dt
    if settle_timer <= 0 then
        settle_timer = 1
        settle()
    end
    save_timer -= dt
    if save_timer <= 0 then
        save_timer = 15
        dirty = true -- keep the league clock in the save
    end
    if dirty then
        persist()
    end

    -- input and app lifetime
    if vise.input.just_pressed("F7") then
        if ui.open then
            ui_close()
        elseif type(vise.gameui) == "table" and vise.gameui.phone.is_open() then
            ui_open("home")
        else
            notify("Take out your phone to open the Sportsbook", false)
        end
    end
    local phone_open = type(vise.gameui) == "table" and vise.gameui.phone.is_open()
    if phone_was_open and not phone_open then
        ui_close() -- the phone was put away
    end
    phone_was_open = phone_open

    if ui.open then
        ui_input()
        refresh -= dt
        if refresh <= 0 or shown_cash < 0 then
            refresh = 1
            shown_cash = wallet(0)
        end
    end
    if ui.open then
        if not screen_frame() then
            no_phone += dt
            if no_phone > 1.5 then
                ui_close() -- nothing to draw on
                notify("Take out your phone to open the Sportsbook", false)
            end
        else
            no_phone = 0
        end
        block_until = vise.time.clock() + 0.3
    elseif rt >= 0 then
        screen_detach()
    end
    -- keep the phone's buttons off while open and briefly after, so the B
    -- that closes the app does not also close the phone
    if vise.time.clock() < block_until then
        block_phone_buttons()
    end
end)

vise.ui.on_hud(function()
    local t = toast
    if t ~= nil then
        if vise.time.clock() > t.until_t then
            toast = nil
            return
        end
        local vw, _ = vise.ui.viewport_size()
        local w = math.min(560, vw - 40)
        local x, y = (vw - w) / 2, 36
        vise.ui.draw_rect(x, y, w, 40, 0.04, 0.06, 0.05, 0.86, 8)
        vise.ui.draw_rect(x, y, 6, 40, if t.good then 0.27 else 0.86, if t.good then 0.86 else 0.3,
            if t.good then 0.55 else 0.3, 1, 3)
        vise.ui.draw_text(x + 18, y + 11, t.text, 1, 1, 1, 1)
    end
end)

vise.on_unload(function()
    pcall(screen_detach)
    if dirty then
        persist()
    end
    if tile_id ~= nil then
        GameUI.phone.remove("app", tile_id)
    end
    if bets_tile ~= nil then
        GameUI.phone.remove("app", bets_tile)
    end
end)

log("Vice Sportsbook " .. VERSION .. " loaded")
