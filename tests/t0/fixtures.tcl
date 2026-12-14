# T0 · the reference fixtures that the website's own code wrote
# (tools/reference_tracks.mjs): every case is there and readable, and the
# website's parser agrees with what the plugin must reproduce.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
testkit begin fixtures

testkit same fixtures_cases [llength [::fptest::cases]] 12
foreach c [::fptest::cases] {
    set d [::fptest::fixture $c]
    testkit check ${c}_has_track {[dict get $d track M] >= 600}
    testkit check ${c}_has_stops {[llength [dict get $d stops]] >= 2}
}
set parsed [::fptest::json parsed.json]
set cll [lindex [dict get $parsed 1CLL chains] 0]
testkit check parsed_1cll_no_calcium {[lsearch -exact [lmap r [dict get $cll residues] {dict get $r resName}] CA] < 0}
set ema [lindex [dict get $parsed 1EMA chains] 0]
testkit check parsed_1ema_has_cro {"CRO" in [lmap r [dict get $ema residues] {dict get $r resName}]}
testkit same maxdiff_triples [::fptest::maxdiff {{0 0 0} {1 2 3}} {{0 0 0.5} {1 2 2}}] 1.0
testkit err maxdiff_lengths {::fptest::maxdiff {1 2} {1}} *length*

# The scenery: shapes, stars and cells the website's scenery code makes
# (tools/reference_scenery.mjs), and the panoramas' colours and pictures
# (tools/panoramas.py).
set sc [::fptest::json scenery.json]
testkit check scenery_fixture_loads {[llength [dict keys $sc]] >= 6 && \
    [dict exists $sc random] && [dict exists $sc icosahedron] && [dict exists $sc box] && \
    [dict exists $sc shapes] && [dict exists $sc eclipse] && [dict exists $sc cellular]}
proc ::fptest::kinds {shapes} {
    set n [dict create]
    foreach s $shapes { dict incr n [dict get $s kind] }
    return $n
}
set k [::fptest::kinds [dict get $sc shapes aurora]]
testkit same scenery_aurora_rocks $k {rock 36}
set k [::fptest::kinds [dict get $sc shapes reef]]
testkit same scenery_reef_rocks [dict get $k rock] 16
testkit same scenery_reef_rods [dict get $k rod] [expr {16 * 6 * 15}]
set k [::fptest::kinds [dict get $sc shapes nebula]]
testkit same scenery_nebula_kinds [lsort -stride 2 $k] {crate 12 hoop 6 rock 3 rod 24}
testkit same scenery_eclipse_stars [llength [dict get $sc eclipse stars]] 3300
testkit same scenery_cellular_cells [llength [dict get $sc cellular cells]] 97
testkit same scenery_icosahedron [llength [dict get $sc icosahedron]] 60
testkit same scenery_box [llength [dict get $sc box]] 36

set sky [::fptest::json scenery_sky.json]
testkit same sky_fixture_loads [lsort [dict keys $sky]] {aurora nebula reef}
foreach name {aurora reef nebula} {
    testkit check sky_${name}_colours {[regexp {^#[0-9a-f]{6}$} [dict get $sky $name top]] && \
        [regexp {^#[0-9a-f]{6}$} [dict get $sky $name horizon]]}
    lassign [dict get $sky $name picture] rel sha
    set file [file join $::plugintest::root $rel]
    testkit check panorama_${name}_exists {[file isfile $file]}
    testkit same panorama_${name}_size [::fptest::jpeg_size $file] {2560 1280}
    testkit same panorama_${name}_sha256 [vmdkit files sha256 $file] $sha
}
testkit err jpeg_size_not_jpeg {::fptest::jpeg_size [file join $::fptest::dir parsed.json]} {*not a JPEG*}

foreach c [::fptest::cases] {
    set d [::fptest::fixture $c]
    testkit check ${c}_has_cruise {[dict exists $d cruise] && [dict get $d cruise steps] == 600 && \
        [llength [dict get $d cruise trace]] == 20}
}
testkit done -min 62
