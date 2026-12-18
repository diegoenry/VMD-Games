# vmdkit::icons — icons as Tk images, from folders of PNG files: a
# plugin names its folder once (vmdkit icons folder Mp $dir), then asks for
# an icon by its name and size (name_24.png), and for its dimmed version
# (name_24_dim.png) for a disabled button. An icon that is not there is ""
# (a widget then shows its text). The kit's own icons are the folder
# "vmdkit" (lib/ui/icons: the flat look's check boxes and radio buttons,
# made by tests/tools/make_ui_icons.py). From the first VMDFlow's icons.tcl.
# docs/modules/icons.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::ui 1.9

namespace eval ::vmdkit::icons {
    # name -> folder
    variable folders [dict create vmdkit [file join [file dirname [file normalize [info script]]] icons]]
    # name,icon,size(,dim) -> image ("" for one not there)
    variable cache
    array set cache {}
    namespace export {[a-z]*}
    namespace ensemble create
}

# A folder of icons, by a name of its own (a plugin's prefix); the images
# of a folder named again are made again when next asked.
proc ::vmdkit::icons::folder {name dir} {
    set call "vmdkit icons folder"
    variable folders
    if {![regexp {^[A-Za-z][A-Za-z0-9_]{0,31}$} $name]} { ::vmdkit::fail {ICONS USAGE} $call "a folder's name is letters, digits or _, not \"$name\"" }
    set d [file normalize $dir]
    if {![file isdirectory $d]} { ::vmdkit::fail {ICONS IO} $call "there is no folder $d" }
    if {[dict exists $folders $name]} { forget $name }
    dict set folders $name $d
    return $d
}
proc ::vmdkit::icons::_dir {call name} {
    variable folders
    if {![dict exists $folders $name]} { ::vmdkit::fail {ICONS USAGE} $call "no folder of icons is named $name (vmdkit icons folder $name dir)" }
    dict get $folders $name
}
proc ::vmdkit::icons::_size {call size} {
    if {![string is integer -strict $size] || $size < 8 || $size > 256} { ::vmdkit::fail {ICONS USAGE} $call "a size is in pixels, 8 to 256, not \"$size\"" }
    return [expr {$size * 1}]
}

# The image of an icon at a size (name_<size>.png); "" when there is none.
proc ::vmdkit::icons::get {name icon {size 24}} {
    set call "vmdkit icons get"
    variable cache
    set d [_dir $call $name]
    set size [_size $call $size]
    set key $name,$icon,$size
    if {[info exists cache($key)]} { return $cache($key) }
    ::vmdkit::ui::_need_tk $call
    set cache($key) [_load [file join $d ${icon}_$size.png]]
}
# The dimmed image of an icon (name_<size>_dim.png), for a disabled button;
# the icon itself when it has no dimmed version.
proc ::vmdkit::icons::dim {name icon {size 24}} {
    set call "vmdkit icons dim"
    variable cache
    set d [_dir $call $name]
    set size [_size $call $size]
    set key $name,$icon,$size,dim
    if {[info exists cache($key)]} { return $cache($key) }
    ::vmdkit::ui::_need_tk $call
    set img [_load [file join $d ${icon}_${size}_dim.png]]
    if {$img eq ""} { set img [get $name $icon $size] }
    set cache($key) $img
}
proc ::vmdkit::icons::_load {f} {
    if {![file readable $f] || [catch {image create photo -file $f} img]} { return "" }
    return $img
}
# The icons a folder has: their names, sorted.
proc ::vmdkit::icons::names {name} {
    set d [_dir "vmdkit icons names" $name]
    set out {}
    foreach f [glob -nocomplain -tails -directory $d *.png] {
        if {[regexp {^(.+)_[0-9]+(_dim)?\.png$} $f -> icon]} { lappend out $icon }
    }
    lsort -unique $out
}
# Forget the images of a folder: they are deleted, and made again when next
# asked.
proc ::vmdkit::icons::forget {name} {
    variable cache
    foreach key [array names cache $name,*] {
        if {$cache($key) ne ""} { catch {image delete $cache($key)} }
        unset cache($key)
    }
    return
}

package provide vmdkit::icons 1.9.0
