# The recordings of the design's prototype (tests/fixtures/<id>.json), as
# dicts: rtest::fixture 1UBQ. See tools/record_prototype.py for what they hold.

package require vmdkit::json
package require vmdkit::files

namespace eval ::rtest {
    # id and chain of each recording
    variable FIXTURES {1UBQ A 1MBN {} 1EMA A}
}

proc ::rtest::fixture {id} {
    vmdkit json parse [vmdkit files read_text [file join $::plugintest::root tests fixtures $id.json]]
}
