---@meta plainroot_validation

---@alias plainroot.validation.Status 'ok'|'invalid-argument'|'out-of-memory'|'internal-error'|'invalid-utf8'|'non-finite-number'|'limit-exceeded'|'sealed'|'index-out-of-range'|'invalid-issue-code'|'invalid-rule'|'not-sealed'
---@alias plainroot.validation.IssueCode 'none'|'required'|'invalid-utf8'|'out-of-range'|'invalid-integer'|'invalid-unsigned-integer'|'invalid-real'|'invalid-boolean'|'too-short'|'too-long'|'pattern-mismatch'|'invalid-email'|'non-finite-number'|'blank'
---@alias plainroot.validation.ValueType 'bool'|'i64'|'u64'|'f64'|'text'
---@alias plainroot.validation.PatternMode 'full'|'partial'

---@class plainroot.validation.Error
---@field status plainroot.validation.Status

---@class plainroot.validation.Parameter
---@field name string
---@field type plainroot.validation.ValueType
---@field value boolean|integer|number|string Unsigned 64-bit parameter values are decimal strings.

---@class plainroot.validation.Issue
---@field code plainroot.validation.IssueCode
---@field field string
---@field parameters plainroot.validation.Parameter[]

---@class plainroot.validation.Report
---@field status plainroot.validation.Status
---@field valid boolean
---@field issues plainroot.validation.Issue[]

---@class plainroot.validation.ParseResult
---@field status 'ok'
---@field type plainroot.validation.ValueType
---@field parsed boolean
---@field valid boolean
---@field value boolean|integer|number|string|nil Unsigned 64-bit values are decimal strings.
---@field issues plainroot.validation.Issue[]

---@class plainroot.validation.ParseOptions
---@field maximum_input_bytes integer? Up to 1 MiB; zero selects the default.
---@field trim_ascii_whitespace boolean?
---@field boolean_case_insensitive_ascii boolean?
---@field boolean_accept_yes_no boolean?
---@field boolean_accept_0_1 boolean?

---@class plainroot.validation.TextOptions
---@field maximum_input_bytes integer? Up to 1 MiB; zero selects the default.

---@class plainroot.validation.Builder
local Builder = {}

---@param minimum integer|number
---@param maximum integer|number
---@return plainroot.validation.Builder|nil builder
---@return plainroot.validation.Error? error
function Builder:is_in_range(minimum, maximum) end

---@return plainroot.validation.Builder|nil builder
---@return plainroot.validation.Error? error
function Builder:is_finite() end

---@return plainroot.validation.Builder|nil builder
---@return plainroot.validation.Error? error
function Builder:is_not_empty() end

---@return plainroot.validation.Builder|nil builder
---@return plainroot.validation.Error? error
function Builder:is_not_blank() end

---@param minimum integer
---@param maximum integer
---@return plainroot.validation.Builder|nil builder
---@return plainroot.validation.Error? error
function Builder:has_length(minimum, maximum) end

---@param maximum integer
---@return plainroot.validation.Builder|nil builder
---@return plainroot.validation.Error? error
function Builder:has_maximum_bytes(maximum) end

---@return plainroot.validation.Builder|nil builder
---@return plainroot.validation.Error? error
function Builder:is_email() end

---@param pattern string RE2 regular expression.
---@param mode plainroot.validation.PatternMode?
---@return plainroot.validation.Builder|nil builder
---@return plainroot.validation.Error? error
function Builder:matches(pattern, mode) end

---@param field string? Optional field path attached to issues.
---@return plainroot.validation.Report
function Builder:validate(field) end

---@class plainroot.validation.Numbers
---@field with fun(value: integer|number): plainroot.validation.Builder|nil, plainroot.validation.Error?
---@field parse_integer fun(text: string, options?: plainroot.validation.ParseOptions): plainroot.validation.ParseResult|nil, plainroot.validation.Error?
---@field parse_unsigned_integer fun(text: string, options?: plainroot.validation.ParseOptions): plainroot.validation.ParseResult|nil, plainroot.validation.Error? The value is returned as a decimal string to preserve all 64 bits.
---@field parse_real fun(text: string, options?: plainroot.validation.ParseOptions): plainroot.validation.ParseResult|nil, plainroot.validation.Error?

---@class plainroot.validation.Booleans
---@field parse fun(text: string, options?: plainroot.validation.ParseOptions): plainroot.validation.ParseResult|nil, plainroot.validation.Error?

---@class plainroot.validation.Text
---@field with fun(value: string, options?: plainroot.validation.TextOptions): plainroot.validation.Builder|nil, plainroot.validation.Error?

---@class plainroot.validation.Module
---@field numbers plainroot.validation.Numbers
---@field booleans plainroot.validation.Booleans
---@field text plainroot.validation.Text
local validation = {}

return validation
