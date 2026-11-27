import gleam/dynamic/decode
import gleam/io
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string

import shared/dice.{type DiceState}
import shared/game.{type Game} as app_game
import shared/player.{type Player, type PlayerGame}

// {
//   event: String,
//   data: {
//     ... (possibly empty)
//   }
// }

pub type AppEvent {
  JoinGame(Game, PlayerGame)
  UpdatePlayerGame(PlayerGame)
  UpdatePlayerList(List(PlayerGame))
  TriggerGameStart(String)
  GameStarted(Game)
  UserRolledDice(String)
  RoomUpdatedGame(Game)
  // Legacy
  UpdatedDiceState(DiceState)
  PlayerUpdatedPlayerGame(PlayerGame)
  // App Status
  ClientConnected(Player)
  ServerConnected
  ServerFoundPlayer(Player)
  NoOp
}

pub fn event_to_json(event: AppEvent) -> json.Json {
  case event {
    JoinGame(game, player_game) -> {
      to_event(
        "join-game",
        Some(
          json.object([
            #("game", app_game.game_to_json(game)),
            #("player_game", player.player_game_to_json(player_game)),
          ]),
        ),
      )
    }
    UpdatePlayerGame(player_game) ->
      to_event(
        "update-player-game",
        Some(player.player_game_to_json(player_game)),
      )
    UpdatePlayerList(player_games) ->
      to_event(
        "update-player-list",
        Some(json.array(player_games, player.player_game_to_json)),
      )
    TriggerGameStart(game_code) ->
      to_event("trigger-game-start", Some(json.string(game_code)))
    GameStarted(game) ->
      to_event("game-started", Some(app_game.game_to_json(game)))
    UserRolledDice(game_code) -> {
      to_event("user-rolled-dice", Some(json.string(game_code)))
    }
    RoomUpdatedGame(game) ->
      to_event("room-updated-game", Some(app_game.game_to_json(game)))
    UpdatedDiceState(dice_state) ->
      to_event("updated-dice-state", Some(dice.dice_state_to_json(dice_state)))
    PlayerUpdatedPlayerGame(player_game) ->
      to_event(
        "player-updated-player-game",
        Some(player.player_game_to_json(player_game)),
      )
    ClientConnected(player) ->
      to_event("client-connected", Some(player.player_to_json(player)))
    ServerConnected -> to_event("server-connected", None)
    ServerFoundPlayer(player) ->
      to_event("server-found-player", Some(player.player_to_json(player)))
    NoOp -> to_event("no-op", None)
  }
}

pub fn event_decoder() -> decode.Decoder(AppEvent) {
  use event <- decode.field("event", decode.string)

  case event {
    "join-game" -> {
      use game <- decode.subfield(["data", "game"], app_game.game_decoder())
      use player_game <- decode.subfield(
        ["data", "player_game"],
        player.player_game_decoder(),
      )

      decode.success(JoinGame(game, player_game))
    }
    "update-player-game" -> {
      use player_game <- decode.field("data", player.player_game_decoder())

      decode.success(UpdatePlayerGame(player_game))
    }
    "update-player-list" -> {
      use player_games <- decode.field(
        "data",
        decode.list(player.player_game_decoder()),
      )

      decode.success(UpdatePlayerList(player_games))
    }
    "trigger-game-start" -> {
      use game_code <- decode.field("data", decode.string)

      decode.success(TriggerGameStart(game_code))
    }
    "game-started" -> {
      use game <- decode.field("data", app_game.game_decoder())
      decode.success(GameStarted(game))
    }
    "user-rolled-dice" -> {
      use game_code <- decode.field("data", decode.string)

      decode.success(UserRolledDice(game_code))
    }
    "room-updated-game" -> {
      use game <- decode.field("data", app_game.game_decoder())
      decode.success(RoomUpdatedGame(game))
    }
    // Legacy
    "updated-dice-state" -> {
      use dice_state <- decode.field("data", dice.dice_state_decoder())
      decode.success(UpdatedDiceState(dice_state))
    }
    "player-updated-player-game" -> {
      use player_game <- decode.field("data", player.player_game_decoder())
      decode.success(PlayerUpdatedPlayerGame(player_game))
    }
    "client-connected" -> {
      use player <- decode.field("data", player.player_decoder())
      decode.success(ClientConnected(player))
    }
    "server-connected" -> {
      decode.success(ServerConnected)
    }
    "server-found-player" -> {
      use player <- decode.field("data", player.player_decoder())
      decode.success(ServerFoundPlayer(player))
    }
    _ -> decode.success(NoOp)
  }
}

// Helper functions

fn to_event(name: String, json_data: Option(json.Json)) -> json.Json {
  case json_data {
    Some(data) -> json.object([#("event", json.string(name)), #("data", data)])
    None -> json.object([#("event", json.string(name))])
  }
}

pub fn event_to_text(event: AppEvent) -> String {
  event_to_json(event) |> json.to_string
}

pub fn parse_event(msg: String) -> AppEvent {
  // io.println("parse_event: " <> msg)
  case json.parse(msg, event_decoder()) {
    Ok(event) -> event
    Error(err) -> {
      case err {
        json.UnexpectedEndOfInput -> io.println("unexpected end of input")
        json.UnexpectedByte(str) -> io.println("unexpected byte: " <> str)
        json.UnexpectedSequence(str) ->
          io.println("unexpected sequence: " <> str)
        json.UnableToDecode(decode_errors) -> {
          io.println("errors when decoding " <> msg <> ":")
          list.map(decode_errors, fn(error) {
            let decode.DecodeError(expected:, found:, path:) = error
            io.println(
              "expected: `"
              <> expected
              <> "` at `"
              <> string.join(path, ".")
              <> "`, found`"
              <> found
              <> "`",
            )
          })
          Nil
        }
      }
      NoOp
    }
  }
}
