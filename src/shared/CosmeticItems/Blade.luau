--!strict
-- Cosmetics for the blade slot: sword and hammer looks. Plain data; the look itself is made in client/Features/Blade.
-- Looks only: nothing here may change damage, speed, size of anything that can be hit, or what others can see of you.
-- A look dresses the handle and trim (roles in Rules/BladeLook). The blade or hammer head keeps its tier's colour.
-- Each part is { hex colour, material name }. `sparks` are a few particles off the tip (rise: studs/s², up or down).

local function look(id: string, name: string, description: string, price: number, color: string, style: any): any
	return { Id = id, Name = name, Description = description, Price = price, Color = color, Look = style }
end

return {
	look("blade_brass", "Brass Fittings", "Warm brass guard and a leather grip.", 80, "C98A3B", {
		grip = { "4A2C1A", "Fabric" },
		band = { "E0A95C", "Metal" },
		pommel = { "B87333", "Metal" },
		guard = { "C98A3B", "Metal" },
		edge = { "FFD98A", "Metal" },
	}),
	look("blade_moss", "Mossbound", "Grown over, with leaves that drift off.", 110, "65A30D", {
		grip = { "3B3A22", "Fabric" },
		band = { "84A544", "Grass" },
		pommel = { "4D7C0F", "Grass" },
		guard = { "5B7A2E", "Grass" },
		edge = { "A3E635", "SmoothPlastic" },
		sparks = { color = "84CC16", rate = 2, rise = -3 },
	}),
	look("blade_candy", "Candy Twist", "Striped like a sweet from the fair.", 140, "F472B6", {
		grip = { "F8FAFC", "SmoothPlastic" },
		band = { "F43F5E", "SmoothPlastic" },
		pommel = { "F472B6", "SmoothPlastic" },
		guard = { "F9A8D4", "SmoothPlastic" },
		edge = { "F43F5E", "SmoothPlastic" },
	}),
	look("blade_rime", "Rime Edge", "Iced over, shedding a little frost.", 170, "7DD3FC", {
		grip = { "1E3A5F", "Fabric" },
		band = { "BAE6FD", "Ice" },
		pommel = { "7DD3FC", "Ice" },
		guard = { "93C5FD", "Ice" },
		edge = { "E0F2FE", "Neon" },
		sparks = { color = "E0F2FE", rate = 4, rise = -2 },
		glow = "7DD3FC",
	}),
	look("blade_ember", "Emberwork", "Charred fittings that still smoulder.", 210, "EA580C", {
		grip = { "1C1917", "Fabric" },
		band = { "EA580C", "Neon" },
		pommel = { "44403C", "Basalt" },
		guard = { "292524", "Basalt" },
		edge = { "FB923C", "Neon" },
		sparks = { color = "F97316", rate = 5, rise = 4 },
		glow = "F97316",
	}),
	look("blade_starlit", "Starlit", "Night-sky fittings with a trail of stars.", 260, "A78BFA", {
		grip = { "1E1B4B", "Fabric" },
		band = { "FDE68A", "Neon" },
		pommel = { "FDE68A", "Neon" },
		guard = { "4C1D95", "Metal" },
		edge = { "C4B5FD", "Neon" },
		sparks = { color = "FDE68A", rate = 6, rise = 0 },
		glow = "A78BFA",
	}),
}
