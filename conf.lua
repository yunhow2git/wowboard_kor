function love.conf(t)
    t.identity = "wow-mahjong-preview"
    t.version = "11.5"
    t.console = false
    t.window.title = "WOWboard · 로컬 연습"
    t.window.width, t.window.height = 1280, 860
    t.window.resizable = true
    t.window.minwidth, t.window.minheight = 960, 645
    t.modules.audio, t.modules.physics, t.modules.joystick = true, false, false
    for _, value in ipairs(arg or {}) do
        if value == "--test" then t.window = false; t.modules.audio=false end
    end
end
