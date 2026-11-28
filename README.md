# Türkiye'de Futbolcu Olmak
*"Becoming a Footballer in Turkey": a mobile football career game*

**▶ Play it in your browser:** https://turkiyede-futbolcu-olmak.netlify.app

You start as a nobody in the neighborhood amateur league, with your dad as your only supporter. You have to climb five divisions to the top flight. Every match is played through short, touch-controlled 3D moments, such as a shot, a pass or a penalty. Between matches you manage your training, money, relationships, the press and a childhood rival who never stops taunting you.

<p align="center">
  <img src="tasarim/ui_kulup_renk_hub.png" width="260" alt="Career hub">
  <img src="tasarim/3d_sahne6_penalti.png" width="260" alt="3D penalty scene">
  <img src="tasarim/3d_vurus_ani.png" width="260" alt="3D shot moment">
</p>

## Features

- **Career across 5 leagues.** It runs from a randomly generated amateur league to a top division inspired by real Turkish clubs, with promotion, relegation, transfer windows and contract offers based on your form.
- **Playable 3D match moments.** There are 6 shooting scenarios (including free kicks, counters and penalties) and 6 passing scenarios (crosses, corners, switches of play), with spin, goalkeeper AI, defensive pressure and difficulty that scales by league.
- **Match rating and xG.** Every action feeds a live match rating. Big chances are scored by xG, and the result changes the simulated match around you.
- **Life simulation.** You plan your week (training, rest, family, side jobs) and buy homes and cars. You also invest, handle injuries, sponsors and agents, and get through press conferences and scandals.
- **Story and rival.** Your childhood friend turned rival, Behlül, climbs the leagues alongside you. Your replies to him and what you buy change how that rivalry plays out.
- **In-game social media.** A feed of fan reactions, transfer rumors and league posts that responds to how you play.
- **Mobile-first.** It is built for portrait touch screens and ships as a web build and an Android APK.

## Tech

- **Engine:** Godot 4 (GDScript), Compatibility renderer for web and mobile
- **Code:** ~15k lines of GDScript across 28 scripts (`scripts/`)
- **3D:** procedural stadium and players, custom shirt shader that prints names and numbers on kits (`shaders/`)
- **Audio:** CC0 recordings from Freesound, with procedurally generated fallbacks (see `audio/KAYNAKLAR.md`)
- **Design notes:** the iteration log and design decisions are in `tasarim/` (Turkish)

## Running locally

1. Install [Godot 4](https://godotengine.org/download).
2. Open `project.godot` and press F5.

> The 3D character models and animations (Mixamo) are not included in this repository because of their license. Without them the game falls back to the built-in procedural player figures. To get the full experience, play the [web build](https://turkiyede-futbolcu-olmak.netlify.app).

## Status

The game is in active development. The career, life and story systems are playable, and a store release is the goal.
