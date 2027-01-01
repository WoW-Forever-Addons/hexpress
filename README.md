# Hexpress

Warlock summon rides for WoW Forever, on Wuber's network.

- **Riders:** `/hx` opens the window. It lists every Warlock who offers a summon right now, with place and fare.
  Pick one, press Request ride, accept the invite and the summon, pay the fare by trade.
- **Warlocks:** stand where you want to summon to and press Offer rides (or `/hx drive`). Your fare: `/hx price 2`
  (1g or more). Requests show in the same window: accept and invite, then tell the rider each step.
- **Find:** a search box for place or driver, favourite places on top (right click a place), your last rides in
  their own tab, open drivers as marks on the world map.
- **Clickers:** any class presses "I can click"; Warlocks ask for clickers and see who offered. The suggested split
  (50% Warlock, 25% each clicker) is a text: Hexpress moves no gold.
- **Whispers:** a Warlock's rider gets one whisper when the summon starts and a thanks after the fare. Each has a
  switch and your own words (`/hx greet <text>`, `/hx thanks <text>`).
- **Quiet:** the window opens only when you open it. No popups, no sounds, no adverts in chat, no update notices.
- **Fair:** every driver is listed alike, by fare and then by name.

Hexpress speaks the protocol of the addon Wuber, so Hexpress and Wuber players find each other. If Wuber itself is
loaded, Hexpress rests.

Commands: `/hx`, `/hx drive`, `/hx price <gold>`, `/hx note <text>`, `/hx greet <text>`, `/hx thanks <text>`, `/hx click`, `/hx cancel`, `/hx options`, `/hx diag`, `/hx help`.

## License and credit

GPL-3.0-only (LICENSE.txt). The folder `Engine/` is the network code of Wuber 4.2.0 by Anita Lift
(https://github.com/WuberAddon/wuber), changed in eight files; NOTICE.txt lists the changes. Hexpress is not made or
endorsed by Wuber's author and uses none of Wuber's art, logo or wordmark.
