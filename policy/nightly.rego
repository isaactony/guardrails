# The nightly check looks at everything that is running, including problems that were there before.
package nightly

import data.main

deny contains main.text(v) if {
	some v in main.found
	main.mode(v.rule) == "block"
	not main.excused(v)
}
