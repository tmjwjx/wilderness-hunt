extends SceneTree

# Export the original flint badge at the resolution used by the desktop bundles.
const ART := """
<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
  <defs>
    <linearGradient id="stone" x1="0" x2="0.82" y1="0" y2="1" gradientUnits="objectBoundingBox">
      <stop offset="0" stop-color="#f4cd83"/>
      <stop offset="0.5" stop-color="#dba056"/>
      <stop offset="1" stop-color="#a75936"/>
    </linearGradient>
    <linearGradient id="stamp" x1="0" x2="0" y1="0" y2="1" gradientUnits="objectBoundingBox">
      <stop offset="0" stop-color="#492519"/>
      <stop offset="1" stop-color="#713a23"/>
    </linearGradient>
  </defs>
  <path fill="#251910" opacity=".26" d="M28 57 94 22 183 21 235 56 249 128 222 207 158 246 78 244 18 201 10 127Z"/>
  <path fill="#553121" stroke="#322017" stroke-width="4" stroke-linejoin="round"
        d="M26 51 92 15 179 16 230 46 244 122 217 198 153 237 75 236 19 191 12 121Z"/>
  <path fill="url(#stone)" d="M32 58 94 22 176 23 221 51 234 121 209 190 149 227 78 225 28 186 22 123Z"/>
  <path fill="#f9d895" opacity=".8" d="M32 58 94 22 176 23 154 29 96 34 40 62 29 119Z"/>
  <path fill="#784128" opacity=".28" d="M221 51 234 121 209 190 149 227 78 225 57 209 91 215 147 217 201 183 228 116Z"/>
  <path fill="#a75d35" opacity=".32" d="M94 22 65 77 31 103 32 58Z M209 190 150 190 123 227 149 227Z"/>
  <path fill="#fff0bb" opacity=".36" d="M154 29 177 32 201 53 176 44Z M40 176 63 193 73 213 48 199Z"/>
  <path transform="translate(0 3)" fill="#f9d895" opacity=".55"
        d="M57 100 62 80 80 69 94 78 98 96 88 117 72 121 60 113Z
           M107 69 121 53 140 54 151 72 149 92 138 107 120 109 106 96Z
           M162 86 180 73 195 79 205 95 199 113 183 126 166 122 158 108Z
           M66 153 79 135 101 129 120 117 139 117 158 131 178 140 192 160 190 179 177 194 154 198 129 192 102 199 81 190 68 175Z"/>
  <path fill="url(#stamp)"
        d="M57 100 62 80 80 69 94 78 98 96 88 117 72 121 60 113Z
           M107 69 121 53 140 54 151 72 149 92 138 107 120 109 106 96Z
           M162 86 180 73 195 79 205 95 199 113 183 126 166 122 158 108Z
           M66 153 79 135 101 129 120 117 139 117 158 131 178 140 192 160 190 179 177 194 154 198 129 192 102 199 81 190 68 175Z"/>
  <path fill="none" stroke="#714225" opacity=".47" stroke-width="2" stroke-linecap="round"
        d="M43 70 58 62 69 61 M195 57 205 64 210 75 M36 157 40 173 46 179 M199 184 192 194 179 203"/>
</svg>
"""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path():
		printerr("Pass the absolute PNG output path after --.")
		quit(2)
		return
	var icon := Image.new()
	var error := icon.load_svg_from_string(ART, 4.0)
	if error != OK or icon.get_size() != Vector2i(1024, 1024):
		printerr("Could not rasterize the flint badge.")
		quit(1)
		return
	quit(0 if icon.save_png(args[0]) == OK else 1)
