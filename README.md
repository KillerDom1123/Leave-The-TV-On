# Leave the TV On (Build 42)

**Give your survivor the brainrot they deserve.**

![A survivor reading in an armchair while a western plays on the TV](docs/armchair.png)

TVs play their own tapes. Fill the cabinet underneath, tick one box in the TV's window, and it works through the lot.

## Why

You know this part of the game. The doors are locked, there's a stack of skill books to get through, and it's hours until morning. You're planning tomorrow's loot run, or working out which YouTube video to put on next.

Sometimes you just want some background noise for your background noise.

A TV and a VHS will do that, for about a minute. Then the tape ends, and it's put the book down, get up, swap the tape, press Play, sit back down, find your page. You do that twice, and then the TV is just furniture.

## What it does

When a tape ends, the TV puts it back in the cabinet, takes out the next one and presses Play. You stay in the armchair, the book gets finished, and there's always something on.

- **Tapes start by themselves.** With its box ticked, a TV that is switched on and showing nothing starts its tape when a player is in range.
- **Tapes play in turn.** After the last tape in the container, it starts again from the first.
- **Volume sets the range.** A quiet TV only starts for someone standing near it. Turn it up and it starts for someone across the room, or parked at your drive-in.
- **Auto-play is opt-in.** The tick box is off by default, and the mod does nothing to a TV until you tick it.

## Setting it up

1. Put a television on top of a cabinet, or next to a shelf or crate.
2. Fill that container with VHS tapes.
3. Make sure the TV has power, and switch it on.
4. In the TV's window, tick **Auto-play tape**.
5. Sit down with a book.

![The TV's window, with the Auto-play tape box ticked under the Stop button](docs/apt.png)

Within a few seconds the TV loads a tape and starts it. When that tape ends, it goes back in the container and the next one comes out.

For a single tape on repeat, skip the container and put the tape in the TV yourself.

## Settings

| Setting | Where | Default | What it does |
|---|---|---|---|
| Auto-play tape | Tick box in the TV's window, under Play | Off | Ticked, the TV starts tapes by itself. Unticked, the mod does not play or move any tapes. |
| Take tapes from nearby storage | Sandbox options, "Leave the TV On" page | On | On, ticked TVs swap tapes with containers on their own square and the eight squares around it. Off, they only replay the tape already in them. |

The sandbox option is chosen when the world is created, and is on in a save that already exists. On a server, an admin can change it later.

## Good to know

- **It is background noise, not a buff.** The game gives a tape's boredom relief and skill XP only the first time your character hears each line, and only within 5 squares of the TV. Once every tape on the shelf has been seen, the TV is pure atmosphere.
- **Zombies can hear it.** Every line a tape plays carries up to about 10 squares indoors at full volume, and further outside. Turn the TV down if you don't trust the doors.
- **Range.** A TV reaches 5 squares at zero volume and 15 to 20 at full volume, depending on the model. Only players on the same floor count.
- **The closest tapes come first.** The TV uses the cabinet it stands on, then containers directly beside it, then ones at its corners. It only moves on to the next when the closer ones have no tapes. If two are equally close it always uses the same one.
- **Walls don't block storage.** A container on the other side of a wall still counts as next to the TV.
- **A tape you insert by hand** goes to the back of the queue if the TV has storage to draw from. Press Play yourself to watch it straight away.
- **Broadcasts are not interrupted.** The mod only starts a tape when the TV isn't showing anything.

## Multiplayer

The mod runs on the server, so every player sees the same TV doing the same thing. On a server there is a gap of a few seconds between one tape ending and the next starting.

## Existing saves

You can add the mod to a save you've already started. The storage option will be on, and every TV's "Auto-play tape" box will be unticked.

Coming from 1.0.0, tick the box on each TV you want to keep playing. In that version it was on for every TV.

You can remove it again too. It adds no items or furniture of its own, so nothing disappears from the world. Your tapes stay wherever they were at the time, in the TV or in the container.

## Credits

Inspired by [Auto Play VHS](https://steamcommunity.com/sharedfiles/filedetails/?id=3168386448), a Build 41 mod that had the idea of TVs starting their own tapes first.

## License

MIT, see [LICENSE](LICENSE). The screenshots show Project Zomboid, and its artwork belongs to The Indie Stone.
