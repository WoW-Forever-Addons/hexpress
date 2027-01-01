# Hexpress

## 1.1.2

- **Fix:** the drivers on the world map no longer run out while only the map is open. An open map now looks
  for drivers itself, far more sparingly than the window. With the marks switched off it asks nothing.

## 1.1.1

- **Note about a newer version:** at the start of the game one line in the chat tells you when another player has a newer version of Hexpress. A switch in the options turns it off.

## 1.1.0

- Tabs: Rides, My rides (your last rides, what they cost, ask the same place again), Clickers, and Drive for Warlocks.
- Clickers: any player says "I can click" and Warlocks who are short can invite them. A Warlock who offers rides
  asks for clickers and sees who offered and who is free. The suggested split goes with the ask: 50% for the
  Warlock, 25% for each clicker; 75% with one clicker of their own, all of it with both. A text only: Hexpress
  moves no gold. It is Wuber's clicker network, so Wuber players are seen too.
- Open drivers as small marks on the world map, with the fares in the tooltip (option, on by default).
- A button in the upper left corner of the world map switches the marks on and off.
- Warlocks: a whisper to your rider when the summon starts (place and fare) and a thanks after the fare. Both have
  a switch, a standard text in English or German and your own words (/hx greet, /hx thanks).
- Warlocks: change the fare in the window, see today's fares, and take a rider out of the group with one click
  (the game wants a click for that).

## 1.0.1

- The text beside the trade window also comes up when the ride was not asked through Hexpress, as long as the
  trade partner is a driver heard on the network.
- The search also finds a place by its zone and by its short name: "plaguelands" and "lhc" find Light's Hope Chapel.
  The zone stands beside the place.
- A search without a hit says so plainly: no open driver for that place right now, and how many are open elsewhere.
- The hint in the status line is short enough to be read.

## 1.0.0

First public release. Everything of 0.3.0 and before, nothing else changed.

## 0.3.0

- Search box: type a place or a driver.
- Favourite places: right click a place, it stays on top of the list. Left click folds a place.
- Last rides: the rides you took, at the end of the list; a driver who is open right now can be picked again there.
- Accepting the invite of the driver you asked and leaving the group after the ride are now on by default
  (options, "As a rider").
- The summon of your driver is accepted for you (options).
- Warlocks: a rider who landed beside you is told so and the trade opens by itself. Only the driver opens the trade.
- Beside the trade window a text says what belongs into the trade. Gold and confirm stay with the player.
- The ride row says what is going on, e.g. that you are being summoned.
- A Warlock who offers rides sees the riders who asked on top.

## 0.2.1

- A ride that ended leaves the window after a minute.
- The window says when the ride network is not joined yet, so an empty list explains itself.
- The window draws at most ten times a second however busy the network is.
- /hx diag also reports the state of the network.

## 0.2.0

- Drivers are listed under a head per place, so you see at a glance where a summon goes.
- Warlocks: casting Ritual of Summoning at a rider tells them "summoning" by itself, and a completed trade with
  at least the fare marks the ride as paid and takes it off the list. The buttons stay for everything else.
- Warlocks: `/hx note <text>` puts a short note beside your name in the list.

## 0.1.1

- A fare is 1g or more: the network sends no free fare, so Hexpress no longer offers one.
- The Cancel button goes once you have arrived (the ride ends with the payment).
- No chat tip about chat channel slots at login, no [Book] link added to chat lines of others.
- Hexpress no longer sets the global name of the addon Wuber.

## 0.1.0

- First version. Warlock summon rides on Wuber's network: riders see every open driver and ask for a ride, Warlocks
  offer rides at the place they stand. Players of Wuber and Hexpress find each other.
- One quiet window in the game's look (/hx). No popups, no sounds, no adverts, no update notices.
- Every driver is listed alike: by fare, then by name.
- Built on the network code of Wuber 4.2.0 by Anita Lift (GPL-3.0-only), see NOTICE.txt.
