# LuaLS stubs

The workspace `.luarc.json` loads the declarations in `lua-stubs/` and sets
the analysis baseline to Lua 5.4 so shared scripts also run on LTS systems. These files describe the project Lua APIs for
Lua Language Server (LuaLS); they do not add runtime modules or alter sandbox
permissions.

Annotate a returned document with the matching type to get completion and
type diagnostics:

```lua
---@type plainroot.wallpaperd.Config
local config = {
  default = { image = false },
  plugins = {},
}

return config
```

Canvas visualizer files use `plainroot.canvas_lua.View`. Toolkit view files use
`plainroot.toolkit_lua.View`, and application manifests use
`plainroot.toolkit_lua.ApplicationManifest`. The optional validation adapter
can be required as `plainroot_validation` when its module is on `package.path`.
The global `include(path)` helper is available to configuration scripts and
returns a value validated by the owning application.

Toolkit view and application manifest files are data documents: their Lua
functions are not executed by the toolkit adapter. Canvas visualizer views are
executable callbacks running in a restricted environment. The stubs describe
the Lua-facing contracts; runtime validation remains authoritative, especially
for cross-field requirements and plugin-defined settings.
