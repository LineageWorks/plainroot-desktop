---@meta

---@alias plainroot.toolkit_lua.Scalar string|number|boolean
---@alias plainroot.toolkit_lua.ButtonStyle 'filled'|'text'|'outlined'|'elevated'|'tonal'
---@alias plainroot.toolkit_lua.Typography 'body'|'display_large'|'display_medium'|'display_small'|'headline_large'|'headline_medium'|'headline_small'|'title_large'|'title_medium'|'title_small'|'body_medium'|'body_small'|'label_large'|'label_medium'|'label_small'
---@alias plainroot.toolkit_lua.ModelKeyType 'text'|'i64'|'u64'
---@alias plainroot.toolkit_lua.ModelValueType 'text'|'bool'|'i64'|'u64'|'f64'
---@alias plainroot.toolkit_lua.NavigationIcon 'add'|'arrow_back'|'arrow_forward'|'check'|'chevron_left'|'chevron_right'|'close'|'delete'|'edit'|'favorite'|'home'|'info'|'menu'|'more'|'search'|'settings'

---@class plainroot.toolkit_lua.LocalizedText
---@field message string Source UTF-8 message.
---@field context string Translator context.

---@class plainroot.toolkit_lua.ParameterReference
---@field param string Name of a reusable component parameter.

---@class plainroot.toolkit_lua.ModelTextReference
---@field item string Text field in the current repeat or table row.

---@alias plainroot.toolkit_lua.TextValue string|plainroot.toolkit_lua.LocalizedText|plainroot.toolkit_lua.ParameterReference|plainroot.toolkit_lua.ModelTextReference

---@class plainroot.toolkit_lua.WidgetBase
---@field flex number? Flexible layout weight, from 0 to 100.
---@field classes string? Space-separated classes from the host stylesheet.
---@field visible_state_key string? State key controlling visibility.
---@field enabled_state_key string? State key controlling enabled state.

---@class plainroot.toolkit_lua.Column: plainroot.toolkit_lua.WidgetBase
---@field type 'column'
---@field children plainroot.toolkit_lua.Widget[]
---@field spacing number?

---@class plainroot.toolkit_lua.Row: plainroot.toolkit_lua.WidgetBase
---@field type 'row'
---@field children plainroot.toolkit_lua.Widget[]
---@field spacing number?

---@class plainroot.toolkit_lua.AdaptiveGrid: plainroot.toolkit_lua.WidgetBase
---@field type 'adaptive_grid'
---@field children plainroot.toolkit_lua.Widget[]
---@field min_column_width number
---@field max_columns integer
---@field spacing number?

---@class plainroot.toolkit_lua.Scroll: plainroot.toolkit_lua.WidgetBase
---@field type 'scroll'
---@field children [plainroot.toolkit_lua.Widget]

---@class plainroot.toolkit_lua.Padding: plainroot.toolkit_lua.WidgetBase
---@field type 'padding'
---@field padding number
---@field children [plainroot.toolkit_lua.Widget]

---@class plainroot.toolkit_lua.Label: plainroot.toolkit_lua.WidgetBase
---@field type 'label'
---@field text plainroot.toolkit_lua.TextValue?
---@field typography plainroot.toolkit_lua.Typography?
---@field binding string? Local string binding.
---@field state_key string? External state key used with binding.

---@class plainroot.toolkit_lua.Paragraph: plainroot.toolkit_lua.WidgetBase
---@field type 'paragraph'
---@field text plainroot.toolkit_lua.TextValue

---@alias plainroot.toolkit_lua.TextRuleType 'required'|'nonblank'|'email'|'length'|'max_bytes'|'pattern'

---@class plainroot.toolkit_lua.TextRule
---@field type plainroot.toolkit_lua.TextRuleType
---@field message plainroot.toolkit_lua.TextValue
---@field minimum integer? Used by length.
---@field maximum integer? Used by length or max_bytes.
---@field pattern string? Used by pattern; RE2 full-match semantics.

---@class plainroot.toolkit_lua.FormField: plainroot.toolkit_lua.WidgetBase
---@field type 'form_field'
---@field label plainroot.toolkit_lua.TextValue
---@field description plainroot.toolkit_lua.TextValue?
---@field binding string
---@field rules plainroot.toolkit_lua.TextRule[]?
---@field children [plainroot.toolkit_lua.TextField|plainroot.toolkit_lua.TextArea]
---@field spacing number?

---@class plainroot.toolkit_lua.TextField: plainroot.toolkit_lua.WidgetBase
---@field type 'text_field'
---@field value string
---@field placeholder plainroot.toolkit_lua.TextValue?
---@field binding string
---@field state_key string? External state key used with binding.
---@field accessible_name plainroot.toolkit_lua.TextValue

---@class plainroot.toolkit_lua.TextArea: plainroot.toolkit_lua.WidgetBase
---@field type 'text_area'
---@field value string
---@field placeholder plainroot.toolkit_lua.TextValue?
---@field binding string
---@field state_key string? External state key used with binding.
---@field accessible_name plainroot.toolkit_lua.TextValue
---@field visible_lines integer?
---@field max_bytes integer?

---@class plainroot.toolkit_lua.Switch: plainroot.toolkit_lua.WidgetBase
---@field type 'switch'
---@field text plainroot.toolkit_lua.TextValue
---@field checked boolean
---@field binding string
---@field state_key string? External state key used with binding.
---@field accessible_name plainroot.toolkit_lua.TextValue?

---@class plainroot.toolkit_lua.Slider: plainroot.toolkit_lua.WidgetBase
---@field type 'slider'
---@field text plainroot.toolkit_lua.TextValue
---@field min number
---@field max number
---@field step number?
---@field value number
---@field binding string
---@field state_key string? External state key used with binding.
---@field accessible_name plainroot.toolkit_lua.TextValue?

---@class plainroot.toolkit_lua.NumberStepper: plainroot.toolkit_lua.WidgetBase
---@field type 'number_stepper'
---@field text plainroot.toolkit_lua.TextValue
---@field min number
---@field max number
---@field step number
---@field value number
---@field binding string
---@field state_key string? External state key used with binding.
---@field accessible_name plainroot.toolkit_lua.TextValue?

---@class plainroot.toolkit_lua.DropdownOption
---@field label plainroot.toolkit_lua.TextValue
---@field value integer

---@class plainroot.toolkit_lua.Dropdown: plainroot.toolkit_lua.WidgetBase
---@field type 'dropdown'
---@field placeholder plainroot.toolkit_lua.TextValue
---@field value integer
---@field options plainroot.toolkit_lua.DropdownOption[]
---@field binding string
---@field state_key string? External state key used with binding.
---@field accessible_name plainroot.toolkit_lua.TextValue

---@class plainroot.toolkit_lua.ActionModelKey
---@field key true Use the current row's model key as the action argument.

---@class plainroot.toolkit_lua.ActionModelField
---@field item string Use a field from the current row as the action argument.

---@alias plainroot.toolkit_lua.ActionArgument plainroot.toolkit_lua.Scalar|plainroot.toolkit_lua.ActionModelKey|plainroot.toolkit_lua.ActionModelField

---@class plainroot.toolkit_lua.Button: plainroot.toolkit_lua.WidgetBase
---@field type 'button'
---@field text plainroot.toolkit_lua.TextValue
---@field action string? Exactly one of action or destination is required.
---@field destination string? Exactly one of action or destination is required.
---@field arguments table<string, plainroot.toolkit_lua.ActionArgument>? Host action arguments.
---@field style plainroot.toolkit_lua.ButtonStyle?
---@field binding string? Local string binding.
---@field accessible_name plainroot.toolkit_lua.TextValue?

---@class plainroot.toolkit_lua.TableColumn
---@field field string Text field in the named model collection.
---@field header plainroot.toolkit_lua.TextValue
---@field width_weight number? Relative column weight.

---@class plainroot.toolkit_lua.Table: plainroot.toolkit_lua.WidgetBase
---@field type 'table'
---@field collection string
---@field columns plainroot.toolkit_lua.TableColumn[]
---@field accessible_name plainroot.toolkit_lua.TextValue

---@class plainroot.toolkit_lua.Repeat: plainroot.toolkit_lua.WidgetBase
---@field type 'repeat'
---@field collection string
---@field template plainroot.toolkit_lua.Widget
---@field spacing number?

---@class plainroot.toolkit_lua.ComponentCall
---@field type 'component'
---@field name string
---@field parameters table<string, plainroot.toolkit_lua.Scalar|plainroot.toolkit_lua.LocalizedText|plainroot.toolkit_lua.ParameterReference>?

---@alias plainroot.toolkit_lua.Widget plainroot.toolkit_lua.Column|plainroot.toolkit_lua.Row|plainroot.toolkit_lua.AdaptiveGrid|plainroot.toolkit_lua.Scroll|plainroot.toolkit_lua.Padding|plainroot.toolkit_lua.Label|plainroot.toolkit_lua.Paragraph|plainroot.toolkit_lua.FormField|plainroot.toolkit_lua.TextField|plainroot.toolkit_lua.TextArea|plainroot.toolkit_lua.Switch|plainroot.toolkit_lua.Slider|plainroot.toolkit_lua.NumberStepper|plainroot.toolkit_lua.Dropdown|plainroot.toolkit_lua.Button|plainroot.toolkit_lua.Table|plainroot.toolkit_lua.Repeat|plainroot.toolkit_lua.ComponentCall

---@class plainroot.toolkit_lua.ComponentDefinition
---@field parameters table<string, plainroot.toolkit_lua.Scalar|plainroot.toolkit_lua.LocalizedText>
---@field root plainroot.toolkit_lua.Widget

---@class plainroot.toolkit_lua.View
---@field api_version 1
---@field root plainroot.toolkit_lua.Widget
---@field components table<string, plainroot.toolkit_lua.ComponentDefinition>?
---@field navigation plainroot.toolkit_lua.Navigation?

---@class plainroot.toolkit_lua.NavigationTab
---@field page string
---@field label plainroot.toolkit_lua.TextValue

---@class plainroot.toolkit_lua.NavigationDestination
---@field id integer
---@field route_id string
---@field label plainroot.toolkit_lua.TextValue
---@field icon plainroot.toolkit_lua.NavigationIcon?
---@field page string? Exactly one of page or tabs is required.
---@field tabs plainroot.toolkit_lua.NavigationTab[]? Exactly one of page or tabs is required.

---@class plainroot.toolkit_lua.NavigationAction
---@field action string
---@field label plainroot.toolkit_lua.TextValue
---@field icon plainroot.toolkit_lua.NavigationIcon
---@field destination string? Route to open when selected.

---@class plainroot.toolkit_lua.Navigation
---@field application_title plainroot.toolkit_lua.TextValue
---@field open_navigation plainroot.toolkit_lua.TextValue
---@field close_navigation plainroot.toolkit_lua.TextValue
---@field start_destination string
---@field destinations plainroot.toolkit_lua.NavigationDestination[]
---@field actions plainroot.toolkit_lua.NavigationAction[]?

---@class plainroot.toolkit_lua.ApplicationManifestIdentity
---@field id string Reverse-domain application ID.
---@field name plainroot.toolkit_lua.LocalizedText
---@field version string

---@class plainroot.toolkit_lua.ApplicationManifest
---@field manifest_version 1
---@field identity plainroot.toolkit_lua.ApplicationManifestIdentity
---@field resources { views: table<string, string> }
---@field windows plainroot.toolkit_lua.ManifestWindow[]
---@field routes plainroot.toolkit_lua.ManifestRoute[]
---@field models plainroot.toolkit_lua.ManifestModel[]
---@field forms plainroot.toolkit_lua.ManifestForm[]
---@field required_capabilities string[]

---@class plainroot.toolkit_lua.ManifestWindow
---@field id string
---@field title plainroot.toolkit_lua.LocalizedText
---@field initial_route string

---@class plainroot.toolkit_lua.ManifestRoute
---@field id string
---@field window string
---@field view string

---@class plainroot.toolkit_lua.ManifestModelField
---@field id string
---@field type plainroot.toolkit_lua.ModelValueType

---@class plainroot.toolkit_lua.ManifestModel
---@field id string
---@field key_type plainroot.toolkit_lua.ModelKeyType
---@field maximum_items integer
---@field fields plainroot.toolkit_lua.ManifestModelField[]

---@class plainroot.toolkit_lua.ManifestForm
---@field id string
---@field view string
---@field fields string[]
