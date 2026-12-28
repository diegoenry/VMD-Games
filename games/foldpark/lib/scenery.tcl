# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::scenery — the website's scenery drawn in VMD around the ride:
# foldpark::landscape's shapes in a molecule FoldPark owns, the sky (the
# website's panorama where the VMD shows background pictures, else its two
# colours or one), the fog as VMD's depth cueing, the shapes' colours lent
# by VMD's named colours. Everything it changes is kept before the first
# change and put back exactly: Off, clear, the track or the scenery's
# molecule gone.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require foldpark::vec 0.1
package require foldpark::track 0.1
package require foldpark::landscape 0.1
package require foldpark::scene 0.1
package require foldpark::player 0.1

namespace eval ::foldpark::scenery {
    namespace import ::foldpark::vec::*
    variable HOST FoldPark
    # the named colours lent to the scenery: never the track's
    variable IDS {17 18 19 20 21 22 23 24 25 26 28 29 30 31 32}
    variable MATERIAL FoldParkFloor
    # the floors', the glows' and the cells' opacity
    variable OPACITY {aurora 0.61 reef 0.70 eclipse 0.35 cellular 0.45}
    # the setting chosen (the window traces it)
    variable Name off
    # what was there before the first change, "" when nothing is changed
    variable Kept ""
    # the sky shown (panorama, gradient, flat; "" with none), the fog's
    # website density, how far the scenery reaches (Å)
    variable Sky ""
    variable Density 0.0
    variable Reach 0.0
    variable Listening ""
    # the VMD shows background pictures (display backgroundmode, the
    # branch feature/background-images); tests may set it 0
    variable Panorama [expr {![catch {display get backgroundmode}]}]
    # the panoramas' directory; tests may point it elsewhere
    variable Pictures [file join [file dirname [file dirname [file normalize [info script]]]] scenery]
}

# Show a setting (one of landscape::names): remembered, and drawn when a
# track is loaded; off puts everything back. Returns the name.
proc ::foldpark::scenery::show {name} {
    variable Name
    set names [::foldpark::landscape::names]
    if {$name ni $names} {
        return -code error -errorcode {FOLDPARK VALUE} "scenery \"$name\": must be one of [join $names {, }]"
    }
    if {$name eq "off"} {
        putback
        set Name off
        return off
    }
    set Name $name
    Draw
    return $name
}

# The setting chosen.
proc ::foldpark::scenery::shown {} { variable Name; return $Name }

# The sky shown: panorama, gradient or flat; "" with none.
proc ::foldpark::scenery::sky {} { variable Sky; return $Sky }

# How far the scenery reaches from the park's centre, in the ride's Å (0 with none).
proc ::foldpark::scenery::reach {} { variable Reach; return $Reach }

# The fog's VMD density for a camera (cockpit, chase: the ride's scale;
# overview: the source molecule's own).
proc ::foldpark::scenery::fog {camera} {
    variable Density
    if {$camera in {cockpit chase}} {
        set s $::foldpark::player::SCALE
    } else {
        # (the model's Å to the ride's)
        set s [expr {[SourceScale] * [Unit]}]
    }
    expr {$Density * $::foldpark::track::WORLD_SCALE / $s}
}

# The source's Å in one of the ride's (1 with no track).
proc ::foldpark::scenery::Unit {} {
    set track [::foldpark::player::track]
    if {$track eq ""} { return 1.0 }
    ::foldpark::track::unit $track
}

# Everything back as it was before the first change, the molecule deleted.
# The setting chosen stays: the next track draws it again.
proc ::foldpark::scenery::putback {} {
    variable HOST
    variable Kept
    variable Listening
    variable Sky
    variable Reach
    variable Density
    variable MATERIAL
    if {$Listening ne ""} {
        vmdkit vmd unlisten $Listening
        set Listening ""
    }
    vmdkit vmd remove_owned -key scenery -exact 1 -host $HOST
    if {$Kept ne ""} {
        foreach {id rgb} [dict get $Kept rgb] { color change rgb $id {*}$rgb }
        dict for {item name} [dict get $Kept colours] { color Display $item $name }
        display backgroundgradient [dict get $Kept gradient]
        set said [PictureBack]
        dict for {k v} [dict get $Kept cue] { display $k $v }
        set opacity [dict get $Kept material]
        if {$opacity eq ""} {
            catch {material delete $MATERIAL}
        } else {
            material change opacity $MATERIAL $opacity
        }
        set Kept ""
        foreach s $said { vmdkit log warn "FoldPark: the background was not put back: $s" }
    }
    set Sky ""
    set Density 0.0
    set Reach 0.0
    ::foldpark::player::reach 0
    return ""
}

# --- drawing ----------------------------------------------------------------------------------

# The setting drawn for the track loaded (nothing without one).
proc ::foldpark::scenery::Draw {} {
    variable HOST
    variable IDS
    variable Name
    variable Listening
    variable Density
    variable Reach
    set track [::foldpark::player::track]
    if {$track eq "" || $Name eq "off"} return
    set park [::foldpark::landscape::park $track]
    set sky [::foldpark::landscape::sky $Name [dict get $park size]]
    set items [::foldpark::landscape::shapes $Name $park]
    set colours [::foldpark::landscape::colours $items]
    foreach c [list [Background $sky] [dict get $sky top] [dict get $sky bottom]] {
        if {$c ne "" && $c ni $colours} { lappend colours $c }
    }
    if {[llength $colours] > [llength $IDS]} {
        return -code error -errorcode {FOLDPARK STATE} \
            "scenery \"$Name\": [llength $colours] colours, more than the [llength $IDS] VMD lends"
    }
    Keep
    try {
        set ids [dict create]
        foreach c $colours id [lrange $IDS 0 [expr {[llength $colours] - 1}]] {
            color change rgb $id {*}[Rgb $c]
            dict set ids $c $id
        }
        Material $Name
        set m [::foldpark::scene::Molecule scenery "FoldPark scenery"]
        # seen in the track's view (the user may have fixed the source)
        ::foldpark::scene::follow $m
        vmdkit vmd overlay $m scenery [Graphics $track $items $ids] -host $HOST
        SetSky $sky $ids
        set Density [dict get $sky density]
        if {[dict get $sky fog] ne "" && $Density > 0} {
            display depthcue on
            display cuemode Exp2
            Fog
        } else {
            display depthcue off
        }
        set Reach [Reach $items $park]
        ::foldpark::player::reach $Reach
        if {$Listening eq ""} { set Listening [vmdkit vmd listen ::foldpark::scenery::Heard] }
    } on error {msg opts} {
        putback
        return -options $opts $msg
    }
    return ""
}

# The colour VMD fades to: the fog's, else the sky's.
proc ::foldpark::scenery::Background {sky} {
    if {[dict get $sky fog] ne ""} { return [dict get $sky fog] }
    dict get $sky background
}

proc ::foldpark::scenery::Rgb {hex} {
    lmap k {1 3 5} { expr {[scan [string range $hex $k [expr {$k + 1}]] %x] / 255.0} }
}

# What the scenery changes, kept once, before its first change.
proc ::foldpark::scenery::Keep {} {
    variable Kept
    variable IDS
    variable MATERIAL
    if {$Kept ne ""} return
    set k [dict create]
    foreach item {Background BackgroundTop BackgroundBot} {
        dict set k colours $item [colorinfo category Display $item]
    }
    dict set k gradient [display get backgroundgradient]
    # (the VMD's background picture, where it has one, whatever Panorama says)
    if {![catch {display get backgroundmode} mode]} {
        dict set k picture [dict create mode $mode image [display get backgroundimage] \
            rotation [display get backgroundrotation] yaw [display get backgroundyaw]]
    }
    foreach c {depthcue cuemode cuedensity} { dict set k cue $c [display get $c] }
    dict set k rgb [concat {*}[lmap id $IDS { list $id [colorinfo rgb $id] }]]
    set opacity ""
    if {$MATERIAL in [material list]} { set opacity [lindex [material settings $MATERIAL] 5] }
    dict set k material $opacity
    set Kept $k
}

# The translucent material of the floors, glows and cells: matte (VMD's
# Diffuse), as the shapes are, so that no highlight shows where the camera
# looks straight down.
proc ::foldpark::scenery::Material {name} {
    variable MATERIAL
    variable OPACITY
    if {$MATERIAL ni [material list]} { material add $MATERIAL copy Diffuse }
    set opacity 0.5
    if {[dict exists $OPACITY $name]} { set opacity [dict get $OPACITY $name] }
    material change opacity $MATERIAL $opacity
}

# The sky: the setting's panorama where the VMD shows one, else its two
# colours (gradient) or one (flat). Background is the fog's colour.
proc ::foldpark::scenery::SetSky {sky ids} {
    variable Sky
    variable Panorama
    variable Pictures
    variable Kept
    color Display Background [dict get $ids [Background $sky]]
    set file ""
    if {$Panorama && [dict get $sky picture] ne ""} {
        set file [file join $Pictures [dict get $sky picture]]
        if {![file readable $file]} { set file "" }
    }
    if {$file ne ""} {
        if {![catch {Picture $file}]} {
            set Sky panorama
            return
        }
        PictureBack
    } elseif {$Sky eq "panorama"} {
        # from a pictured setting: the user's picture and mode back first
        PictureBack
    }
    set feature [dict exists $Kept picture]
    if {[dict get $sky top] ne ""} {
        color Display BackgroundTop [dict get $ids [dict get $sky top]]
        color Display BackgroundBot [dict get $ids [dict get $sky bottom]]
        display backgroundgradient on
        if {$feature} { display backgroundmode gradient }
        set Sky gradient
    } else {
        display backgroundgradient off
        if {$feature} { display backgroundmode solid }
        set Sky flat
    }
}

# The panorama shown, turning with the view (every call to VMD's background
# picture is here).
proc ::foldpark::scenery::Picture {file} {
    display backgroundimage $file
    display backgroundmode panorama
    display backgroundrotation follow
    display backgroundyaw 0
}

# The background picture's settings as kept. The picture goes back before
# the mode: clearing it sets the mode to solid, and the image and panorama
# modes need one. Returns what VMD refused.
proc ::foldpark::scenery::PictureBack {} {
    variable Kept
    if {$Kept eq "" || ![dict exists $Kept picture]} { return {} }
    set p [dict get $Kept picture]
    set said {}
    foreach {k v} [list backgroundrotation [dict get $p rotation] backgroundyaw [dict get $p yaw] \
        backgroundimage [dict get $p image] backgroundmode [dict get $p mode]] {
        if {[catch {display $k $v} err]} { lappend said $err }
    }
    return $said
}

# The fog's density for the camera the ride shows now.
proc ::foldpark::scenery::Fog {} {
    variable Density
    if {$Density <= 0 || [display get depthcue] ne "on"} return
    set st [::foldpark::player::status]
    set camera overview
    if {[dict get $st state] in {riding paused}} { set camera [dict get $st camera] }
    display cuedensity [fog $camera]
}

# The source molecule's view scale (1 without one).
proc ::foldpark::scenery::SourceScale {} {
    set src [::foldpark::player::source_mol]
    if {$src eq "" || $src ni [molinfo list]} { return 1.0 }
    set s [lindex [molinfo $src get scale_matrix] 0 0 0]
    if {$s <= 0} { return 1.0 }
    return $s
}

# How far the items reach from the park's centre, plus the park's radius, in the ride's Å.
proc ::foldpark::scenery::Reach {items park} {
    set c [dict get $park center]
    set far 0.0
    foreach it $items {
        set extra 0.0
        switch -- [lindex $it 0] {
            triangle { set ps [lrange $it 2 4] }
            cylinder { set ps [lrange $it 2 3]; set extra [lindex $it 4] }
            sphere { set ps [list [lindex $it 2]]; set extra [lindex $it 3] }
            point { set ps [list [lindex $it 2]] }
            line { set ps [lrange $it 2 3] }
            disc { set ps [list [lindex $it 2]]; set extra [lindex $it 3] }
            default { set ps {} }
        }
        foreach p $ps { set far [expr {max($far, [dist $p $c] + $extra)}] }
    }
    expr {($far + [dict get $park radius]) / $::foldpark::track::WORLD_SCALE}
}

# The items as graphics commands, in Ångström: points through the track's
# to_angstrom, lengths ÷ WORLD_SCALE, × the track's unit; a colour or a material sent when it
# changes.
proc ::foldpark::scenery::Graphics {track items ids} {
    variable MATERIAL
    set W [expr {$::foldpark::track::WORLD_SCALE / [::foldpark::track::unit $track]}]
    set out [list {materials on} {material Diffuse}]
    set colour ""
    set material opaque
    foreach it $items {
        set hex [lindex $it 1]
        if {$hex ne $colour} {
            lappend out [list color [dict get $ids $hex]]
            set colour $hex
        }
        set kind [lindex $it 0]
        set want opaque
        if {$kind eq "sphere"} { set want [lindex $it 4] }
        if {$kind eq "disc"} { set want [lindex $it 5] }
        if {$want ne $material} {
            if {$want eq "floor"} { lappend out [list material $MATERIAL] } else { lappend out {material Diffuse} }
            set material $want
        }
        switch -- $kind {
            triangle {
                foreach {- - a b c} $it break
                lappend out [list triangle [A $track $a] [A $track $b] [A $track $c]]
            }
            cylinder {
                foreach {- - a b r} $it break
                lappend out [list cylinder [A $track $a] [A $track $b] radius [F [expr {$r / $W}]] \
                    resolution 8 filled yes]
            }
            sphere {
                foreach {- - p r} $it break
                lappend out [list sphere [A $track $p] radius [F [expr {$r / $W}]] resolution 20]
            }
            point {
                lappend out [list point [A $track [lindex $it 2]]]
            }
            line {
                foreach {- - a b} $it break
                lappend out [list line [A $track $a] [A $track $b] width 1]
            }
            disc {
                foreach {- - centre r segments - normal} $it break
                foreach tri [Disc $centre $r $segments $normal] {
                    lappend out [list triangle {*}[lmap p $tri { A $track $p }]]
                }
            }
        }
    }
    return $out
}

proc ::foldpark::scenery::F {x} { format %.3f $x }
proc ::foldpark::scenery::A {track p} { lmap x [::foldpark::track::to_angstrom $track $p] { format %.3f $x } }

# A disc as a fan of triangles facing normal.
proc ::foldpark::scenery::Disc {centre r segments normal} {
    set n [norm $normal]
    set a {1 0 0}
    if {abs([lindex $n 0]) > 0.9} { set a {0 0 1} }
    set u [norm [cross $n $a]]
    set v [cross $n $u]
    set ring {}
    for {set k 0} {$k <= $segments} {incr k} {
        set t [expr {2 * acos(-1) * $k / $segments}]
        lappend ring [add $centre [add [mul $u [expr {$r * cos($t)}]] [mul $v [expr {$r * sin($t)}]]]]
    }
    set out {}
    for {set k 0} {$k < $segments} {incr k} {
        lappend out [list $centre [lindex $ring $k] [lindex $ring [expr {$k + 1}]]]
    }
    return $out
}

# --- listening --------------------------------------------------------------------------------

# The player's news: a track loaded draws the setting for its park, the
# track gone puts everything back, the camera or the ride's state sets the
# fog's density.
proc ::foldpark::scenery::Heard {args} {
    if {[llength $args] == 1} {
        # VMD's molecules changed: the scenery's molecule gone puts everything back
        variable Kept
        variable HOST
        variable Name
        if {$Kept ne "" && [vmdkit vmd owned scenery -host $HOST] eq ""} {
            putback
            set Name off
        }
        return
    }
    switch -- [lindex $args 0] {
        load { Draw }
        stop { if {[::foldpark::player::track] eq ""} { putback } }
        camera - state { Fog }
    }
}

::foldpark::player::on ::foldpark::scenery::Heard

package provide foldpark::scenery 0.1.0
