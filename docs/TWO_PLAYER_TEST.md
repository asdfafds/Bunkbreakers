# Testing with two players

A normal playtest has one player, so sword fights can't be checked with it. Studio can open two.

## By hand
1. Open the place in Studio.
2. In the top bar, open the test mode dropdown next to the Play button and choose **Server & Clients**.
3. Set the number of players to **2**, then press **Play** (or F7). A server window and two player windows open.
4. Wait about 10 seconds. Both players appear on their own team's island.
5. When done, press **End Session** in any window. It closes all of them.

## What to look for
- The two players are on different team colors.
- Walk or bridge to the other player and click to swing. Their health drops and they are pushed back.
- No rubber-banding: after a hit they don't snap back to where they were, in either window.
- Wood sword against Cloth armor takes 8 hits. The winner gets the loser's resources.
- With the bed up, the loser returns to their base after 5 seconds.
- Break the bed, defeat them again: "Final kill!", your team wins, and about 10 seconds later both are in the lobby.
- A second match starts by itself, with fresh inventories.
- The Output window shows no red errors.

If both players say the match started but one is still in the lobby, that window loaded too slowly: end and retry.

## Automatic version
In the edit window (not while playing), paste this into the Command Bar (View > Command Bar) and press Enter.
It plays the steps above by itself in about a minute, closes the windows and prints the results:

    print(game:GetService("HttpService"):JSONEncode(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, { twoPlayer = true })))

The script that does this is `src/server/Features/TwoPlayerDriver.luau`. It only runs in Studio during this test.
