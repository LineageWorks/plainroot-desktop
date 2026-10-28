---@meta

---Load and return another configuration table using a path relative to the
---current Lua file, or an absolute path inside the configured include roots.
---The host validates the returned values against the owning application's
---schema. This helper does not add arbitrary modules or filesystem access.
---@param path string
---@return any value
function include(path) end
