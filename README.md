# Vice Sportsbook

A betting app drawn on the GTA VI story-mode phone, built on **VISE 0.9.x** (Luau). Inspired by Leonida Exchange.

Six sports follow the game's own calendar and clock (local Leonida time, shown in 12-hour US style) with realistic weekly schedules: soccer-style football on Saturday afternoons and evenings, Sunday evenings and some Wednesdays, American football on Sundays and Monday nights, evening basketball, tennis tournament weeks, race meetings on Wednesdays and Saturdays, and cricket at the weekend. Some days have nothing on. Every league, team, player, horse and logo is fictional and original:

| Sport | Competition | Markets |
| --- | --- | --- |
| Football | Leonida League (12 clubs) | 1X2, Goals 2.5 |
| American football | Leonida Gridiron League (8 teams) | Moneyline, Spread, Total points |
| Basketball | Leonida Hoops League (8 teams) | Moneyline, Spread, Total points |
| Tennis | Leonida Open (12 players) | Winner, First set, Sets |
| Horse racing | Vice City Downs (10 horses, 8 per race) | Win, Top 3 |
| Cricket | Leonida Premier T20 (8 teams) | Winner, 1st innings runs |

Matches play out live (scores, quarters and clock, sets, overs, race positions). Odds come from simulating each match many times, with a 6% bookmaker margin. Stakes ($100 to $10,000) come out of your BuckMe bank account. Winnings are paid back into it when the match ends, with a pop-up at the top of the screen.

Bets, history and the league clock are kept in your **story save**. Loading an older save rewinds the sportsbook along with your money.

**[Download the latest release](https://github.com/LajlaCode/vice-sportsbook/releases/latest)**

## Install

1. Close the game.
2. Copy the `scripts` folder from this ZIP into your VODKA runner folder (next to `vodka.exe`). It adds:
   - `scripts/vice_sportsbook.luau`
   - `scripts/vice_sportsbook/icon.png`
   - `scripts/vice_sportsbook/atlas.png` (font: DM Sans, SIL Open Font License; club crests)
3. Optional: set `enable_overlay = true` in `vise.ini` to see the win/loss pop-ups at the top of the screen. The app itself draws on the phone without it.
4. Check that `scripts/lib/phone_app.luau` and `scripts/lib/game_ui.luau` exist. They ship with the VISE runner bundle. If they're missing, copy them from the VISE repository's `scripts/lib/` folder.
5. Start Story Mode and open **Sportsbook** on the phone. With the phone out, **F7** also opens and closes it.

`vise.log` should show `[Sportsbook] Vice Sportsbook 2.1.2 loaded` and, once the phone has been opened, `phone tile registered`.

## Controls

| Action | Keyboard | Xbox |
| --- | --- | --- |
| Move | ↑ ↓ | D-pad ↑ ↓ |
| Change sport (sport bar), odds, market, pick or stake | ← → | D-pad ← → |
| Matches, My bets, History tabs | Q / E | LB / RB |
| Select / place bet / cancel an open bet | Enter | A |
| Back / close | Backspace or Ctrl | B |
| Open or close (phone out) | F7 | — |

## Limits

- Up to 10 open bets. The 50 most recent settled bets are kept in the History tab.
- Betting is disabled while no story save is loaded, or if `VISE::_ADD_CASH` isn't available on your build.
- If a payout can't be credited (for example while your inventory is loading), it's held as *Payout waiting* and retried every second.

## Remove

With the game closed, delete `scripts/vice_sportsbook.luau` and the `scripts/vice_sportsbook` folder.

All teams, leagues and odds are fictional. Bets use in-game money only.

## License

Vice Sportsbook is released under the [MIT License](LICENSE). The DM Sans font drawn into the app's picture is under the SIL Open Font License; see [THIRD-PARTY-NOTICES.txt](THIRD-PARTY-NOTICES.txt).
