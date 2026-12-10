hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })

-- Hyprland's default spring: slightly underdamped (ratio ~0.78), for new
-- windows. Window moves and resizes stay on a curve: an app redraws at its
-- new size at once, and the spring's long tail left the window's background
-- and border creeping in behind it.
hl.curve("easy", { type = "spring", mass = 1, stiffness = 238.1191, damping = 24.21279333 })
-- For workspace slides: damped to ratio 0.9, so it overshoots ~0.15% of the
-- slide, not ~1.9%, which across a whole screen read as a bounce (ratio
-- 0.83, half that overshoot, felt no different); and stiffer, so it settles
-- in ~0.22s, not ~0.29s
hl.curve("settle", { type = "spring", mass = 1, stiffness = 400, damping = 36 })

for _, animation in ipairs({
	{ leaf = "global", speed = 10, bezier = "default" },
	{ leaf = "border", speed = 5.39, bezier = "easeOutQuint" },
	{ leaf = "windows", speed = 4.79, bezier = "easeOutQuint" },
	{ leaf = "windowsIn", speed = 4.1, spring = "easy", style = "popin 87%" },
	{ leaf = "windowsOut", speed = 1.49, bezier = "linear", style = "popin 87%" },
	{ leaf = "fadeIn", speed = 1.73, bezier = "almostLinear" },
	{ leaf = "fadeOut", speed = 1.46, bezier = "almostLinear" },
	{ leaf = "fade", speed = 3.03, bezier = "quick" },
	{ leaf = "layers", speed = 3.81, bezier = "easeOutQuint" },
	{ leaf = "layersIn", speed = 4, bezier = "easeOutQuint", style = "fade" },
	{ leaf = "layersOut", speed = 1.5, bezier = "linear", style = "fade" },
	{ leaf = "fadeLayersIn", speed = 1.79, bezier = "almostLinear" },
	{ leaf = "fadeLayersOut", speed = 1.39, bezier = "almostLinear" },
	{ leaf = "workspaces", speed = 4, spring = "settle", style = "slide" },
}) do
	animation.enabled = true
	hl.animation(animation)
end
