# Changelog

## Unreleased

- Well Rested rank is no longer guessed. The game reports the same thing at every
  rank, so detection read 0 or 5 whatever the real rank was. Set it once per
  character: right-click the row, use the settings, or type `/rested rank 0-5`.
  RestedAlts asks once for each character, and until it's set the times show a
  `?` and assume rank 0. Ranks you already set by hand are kept.
- The window scrolls when there are more characters than fit on the screen.
## 0.2.0

Restart the game fully after updating. A `/reload` isn't enough this time.

- New **Size** setting (70-150%): use the slider in the settings, or drag the window's bottom-right corner.
- New **Colours** setting with choices for colour blindness. By default it follows the game's own Colorblind Filter.
- New **Show class names** setting: writes each class under the name, so you don't have to tell it by colour. Off unless the game's UI Colorblind Mode is on.
- Full characters now have a warning sign as well as a colour. Slow resting is grey, so orange only means full.
- "Forget character" in the right-click menu now asks first.
- Hidden characters come back with a "+ Show hidden" link at the bottom.
- `/rested settings` opens the settings.
- Fixed: some symbols the game font can't draw.

## 0.1.2

- Characters hidden with "Don't track" can be brought back: the window footer
  shows "N hidden · show", which lists them as dimmed rows. Right-click one and
  choose **Track again**.
- `/rested track <name>` does the same from chat.

## 0.1.1

- Fixed: Well Rested was detected as rank 5 on every character, because the
  game shows the top rank's description even at rank 0. Characters that don't
  know the talent now read rank 0, and the wrong rank 5 is cleared on update
  (each character re-detects the next time you log into it).
- `/rested rank` with no argument shows this character's current rank, and its
  usage text shows "auto" in full.
- The row tooltip explains the "?" on Full in.

## 0.1.0

First release, for WoW Forever 1.60.1.

- Tracks rested XP for every character on the account, across all Forever
  rulesets, shown by full name ("First Family").
- `/rested` window (or the minimap button): one row per character with where it
  logged out (inn / city or world), rested bubbles and bar, and time until full.
  The character you're playing is pinned at the top. Max-level characters are
  dimmed at the bottom or hidden.
- Row tooltip with exact numbers; right-click a row to set its Well Rested rank,
  stop tracking it, or forget it.
- Well Rested (Legacy talent) rank is detected automatically, with a manual
  override per character.
- Login summary of alts that are full or filling soon, and a warning when you
  log out outside an inn or city.
- Settings in Options → AddOns → RestedAlts, with a "This character" page.

## 0.1.0-alpha1

First alpha, for WoW Forever 1.60.1.

- Tracks rested XP for every character on the account, across all Forever
  rulesets, shown by full name ("First Family").
- `/rested` window (or the minimap button): one row per character with where it
  logged out (inn / city or world), rested bubbles and bar, and time until full.
  The character you're playing is pinned at the top. Max-level characters are
  dimmed at the bottom or hidden.
- Row tooltip with exact numbers; right-click a row to set its Well Rested rank,
  stop tracking it, or forget it.
- Well Rested (Legacy talent) rank is detected automatically, with a manual
  override per character.
- Login summary of alts that are full or filling soon, and a warning when you
  log out outside an inn or city.
- Settings in Options → AddOns → RestedAlts, with a "This character" page.
