--!strict
-- Cosmetics for the title slot: words under your name. Plain data; the look itself is made in client/Features/Title.
-- Looks only: nothing here may change damage, speed, size of anything that can be hit, or what others can see of you.
-- Name is the text shown. Colours stay pale so that no title reads as a team colour.
local function title(id: string, name: string, description: string, price: number, color: string)
	return { Id = id, Name = name, Description = description, Price = price, Color = color }
end

return {
	title("title_bunkbuddy", "Bunk Buddy", "Saves you the bottom bunk.", 60, "F4E9D8"),
	title("title_islandhopper", "Island Hopper", "One more island before lunch.", 75, "D8F4E4"),
	title("title_plankbyplank", "Plank by Plank", "Every bridge starts with one block.", 90, "F2DFC2"),
	title("title_silversaver", "Silver Saver", "Just a few more before shopping.", 105, "E3E9F2"),
	title("title_cloudnapper", "Cloud Napper", "Dreams above the drop.", 125, "DCEEFA"),
	title("title_bridgedaydreamer", "Bridge Daydreamer", "Taking the scenic way across.", 145, "EBE0F8"),
	title("title_blanketfortfan", "Blanket Fort Fan", "Pillows make everything better.", 170, "F8E0EA"),
	title("title_stargazer", "Stargazing Islander", "Up late, counting lights in the sky.", 200, "FBF3C8"),
}
