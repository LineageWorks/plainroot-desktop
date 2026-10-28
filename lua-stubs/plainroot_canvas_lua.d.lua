---@meta

---@alias plainroot.canvas_lua.RGBA [number, number, number, number]
---@alias plainroot.canvas_lua.Point [number, number]
---@alias plainroot.canvas_lua.PolylinePoint [number, number, number, number, number, number]

---@alias plainroot.canvas_lua.ThemeColorName
---| 'canvas'
---| 'surface'
---| 'surface_variant'
---| 'text_primary'
---| 'text_secondary'
---| 'accent'
---| 'on_accent'
---| 'focus'
---| 'danger'
---| 'primary'
---| 'on_primary'
---| 'on_surface'
---| 'on_surface_variant'
---| 'error'
---| 'surface_container_low'
---| 'surface_container'

---@class plainroot.canvas_lua.GradientStop
---@field [1] number Offset in the inclusive range 0..1.
---@field [2] plainroot.canvas_lua.RGBA

---@class plainroot.canvas_lua.GradientPaint
---@field type 'linear'|'radial'
---@field points [plainroot.canvas_lua.Point, plainroot.canvas_lua.Point]
---@field stops plainroot.canvas_lua.GradientStop[] Two to four ordered stops.

---@alias plainroot.canvas_lua.Paint plainroot.canvas_lua.RGBA|plainroot.canvas_lua.GradientPaint

---@class plainroot.canvas_lua.Area
---@field x number Origin of the render area in output logical coordinates.
---@field y number Origin of the render area in output logical coordinates.
---@field width number Render area width in logical coordinates.
---@field height number Render area height in logical coordinates.
---@field scale number Output scale factor.

---@class plainroot.canvas_lua.Theme
---@field colors table<plainroot.canvas_lua.ThemeColorName, plainroot.canvas_lua.RGBA>
---@field dark boolean
---@field high_contrast boolean

---@class plainroot.canvas_lua.FrameContext
---@field area plainroot.canvas_lua.Area
---@field theme plainroot.canvas_lua.Theme
---@field time number Seconds since the view started.
---@field delta number Seconds since the previous render call.
---@field frame integer Frame index.
---@field data plainroot.canvas_lua.FrameData

---@class plainroot.canvas_lua.FrameData
---@field bars number[]? Normalized spectrum levels, normally in 0..1.
---@field waveform number[]? Normalized PCM samples, normally in -1..1.
---@field gap number? View-specific spacing value.
---@field corner_radius number? View-specific bar corner radius.
---@field [string] any Additional host-provided view data.

---@class plainroot.canvas_lua.Canvas
---@field rect fun(x: number, y: number, width: number, height: number, fill: plainroot.canvas_lua.Paint, radius?: number, stroke?: plainroot.canvas_lua.Paint, stroke_width?: number) Draw a filled rectangle, optionally with rounded corners and a stroke.
---@field circle fun(x: number, y: number, radius: number, fill: plainroot.canvas_lua.Paint, stroke?: plainroot.canvas_lua.Paint, stroke_width?: number) Draw a filled circle with an optional stroke.
---@field ellipse fun(x: number, y: number, radius_x: number, radius_y: number, fill: plainroot.canvas_lua.Paint, stroke?: plainroot.canvas_lua.Paint, stroke_width?: number) Draw a filled ellipse with an optional stroke.
---@field line fun(x1: number, y1: number, x2: number, y2: number, color: plainroot.canvas_lua.RGBA, thickness?: number) Draw a solid-color line. Thickness defaults to 2.
---@field curve fun(x1: number, y1: number, control1_x: number, control1_y: number, control2_x: number, control2_y: number, x2: number, y2: number, color: plainroot.canvas_lua.RGBA, thickness?: number) Draw a cubic Bezier curve using a solid color.
---@field polyline fun(points: plainroot.canvas_lua.PolylinePoint[], thickness: number) Draw a gradient-colored polyline. Each point is {x, y, red, green, blue, alpha}.

---@class plainroot.canvas_lua.View
---@field api_version 1 Required canvas Lua API version.
---@field bar_count integer? Requested spectrum bars, from 0 to 1024. Zero means the view does not use spectrum bars.
---@field render fun(ctx: plainroot.canvas_lua.FrameContext, canvas: plainroot.canvas_lua.Canvas): nil Called once for each rendered frame.
