# arcade part stage — VMD's display taken for the game and given back. What the game changes
# (projection, clips, fog, background, colours, lights, axes, what is shown) is kept first
# and put back at the end, also after an error on the way. An effect this VMD does not know
# is tried once and left out; can says which there are.
#
# Settings: PALETTE {id name {r g b} …} the game's colours, on ids of VMD's; NIGHT the name
# of the background's; SURFACE, GLOW the names of its two materials.

::vmdgames::arcade::first {
    Kept ""
    Mols {}
    Can {glow 0 panorama 0 ao 0 shadows 0}
    Stuff {}
    Plain 0
    PROPS {projection height distance depthcue cuemode cuedensity antialias ambientocclusion shadows
        backgroundgradient backgroundfit backgroundyaw backgroundrotation backgroundimage backgroundmode}
}
# Kept: what was there, "" when the game has nothing of VMD's. Mols: the game's molecules,
# key molid …. Stuff: materials of its own beside the two. Plain 1: without the costly light
# effects, for a slow computer. PROPS: the display's properties the game sets, in the order
# they are put back (the picture before the mode that shows it).

# A colour of the game's by its name. It is asked many times for each picture: the names
# are kept in a dict, made at the first call after the part is placed (the palette is a
# setting: it is another only then).
variable Hues {}
proc hue {name} {
    variable Hues
    if {$Hues eq ""} {
        variable PALETTE
        set Hues {black 16 white 8 silver 6}
        # (of a name twice in the palette, the first counts)
        for {set i [expr {[llength $PALETTE] - 3}]} {$i >= 0} {incr i -3} { dict set Hues [lindex $PALETTE $i+1] [lindex $PALETTE $i] }
    }
    dict get $Hues $name
}

proc can {what} { variable Can; dict get $Can $what }

proc is_on {} { variable Kept; expr {$Kept ne ""} }

# The display taken: image is the panorama's file, "" for none.
proc on {image} {
    variable Kept
    if {$Kept ne ""} return
    set Kept [Keep]
    if {[catch { Take $image } err opts]} {
        putback
        return -options $opts $err
    }
    return ""
}

proc Keep {} {
    variable PROPS
    variable PALETTE
    set k [dict create props {} rgb {} colours {} lights {} axes [axes location] drawn {} views {} top [molinfo top]]
    foreach p $PROPS { if {![catch {display get $p} v]} { dict lappend k props $p $v } }
    foreach p {nearclip farclip cuestart cueend} { dict set k $p [display get $p] }
    foreach {id - -} $PALETTE { dict lappend k rgb $id [colorinfo rgb $id] }
    foreach i {Background BackgroundTop BackgroundBot} { dict lappend k colours $i [colorinfo category Display $i] }
    for {set i 0} {$i < [light num]} {incr i} { dict lappend k lights $i [light $i status] [light $i pos] }
    foreach m [molinfo list] {
        dict lappend k drawn $m [molinfo $m get drawn]
        dict lappend k views $m [Views $m]
    }
    return $k
}

proc Views {m} { molinfo $m get {center_matrix rotate_matrix scale_matrix global_matrix} }

proc Take {image} {
    variable Can
    variable NIGHT
    variable Plain
    variable PALETTE
    variable GLOW
    variable SURFACE
    set Can {glow 0 panorama 0 ao 0 shadows 0}
    foreach m [molinfo list] { if {[molinfo $m get drawn]} { mol off $m } }
    foreach {id - rgb} $PALETTE { color change rgb $id {*}$rgb }
    foreach i {Background BackgroundTop BackgroundBot} { color Display $i [hue $NIGHT] }
    display projection Perspective
    display distance -2.0
    display height 4.4
    clips 0.05 130
    display depthcue on
    display cuemode Linear
    fog 34 100
    axes location Off
    for {set i 0} {$i < [light num]} {incr i} { light $i [expr {$i < 2 ? "on" : "off"}] }
    display backgroundgradient off
    # surfaces a little shiny, and one that gives light of its own
    if {$SURFACE ni [material list]} { material add $SURFACE copy Opaque }
    foreach {p v} {ambient 0.10 specular 0.28 diffuse 0.78 shininess 0.62} { material change $p $SURFACE $v }
    if {$GLOW ni [material list]} { material add $GLOW copy Opaque }
    foreach {p v} {ambient 0.0 specular 0.15 diffuse 0.30 shininess 0.50} { material change $p $GLOW $v }
    dict set Can glow [expr {![catch { material change emission $GLOW 0.62 }]}]
    if {!$Plain} {
        dict set Can ao [expr {![catch { display get ambientocclusion; display ambientocclusion on }]}]
        dict set Can shadows [expr {![catch { display get shadows; display shadows on }]}]
    }
    if {$image ne "" && [file readable $image]} {
        dict set Can panorama [expr {![catch {
            foreach p {backgroundmode backgroundimage backgroundyaw backgroundrotation} { display get $p }
            display backgroundimage $image
            display backgroundyaw 0
            display backgroundmode panorama
        }]}]
    }
    if {![dict get $Can panorama] && ![catch {display get backgroundmode}]} { display backgroundmode solid }
}

# The clips: VMD refuses, without a word, a near one behind the far one.
proc clips {near far} {
    display farclip set $far
    display nearclip set $near
    display farclip set $far
}

# The haze from one depth to another; it refuses a start behind the end the same way.
proc fog {from to} {
    display cuestart 0
    display cueend $to
    display cuestart $from
}

# The game's molecule of that key: made when there is none.
proc made {key title} {
    variable Mols
    if {[dict exists $Mols $key] && [dict get $Mols $key] in [molinfo list]} { return [dict get $Mols $key] }
    set top [molinfo top]
    set m [mol new]
    mol rename $m $title
    if {$top >= 0 && $top in [molinfo list]} { mol top $top }
    dict set Mols $key $m
    return $m
}

proc id {key} { variable Mols; dict get $Mols $key }

proc has {key} { variable Mols; dict exists $Mols $key }

proc mine {} { variable Mols; dict values $Mols }

# 1 while every molecule of the game's is still there (the user may delete them).
proc intact {} {
    variable Mols
    set there [molinfo list]
    foreach m [dict values $Mols] { if {$m ni $there} { return 0 } }
    return 1
}

# Molecules of the game's gone: those whose key matches the pattern.
proc drop {pattern} {
    variable Mols
    set there [molinfo list]
    foreach {key m} $Mols {
        if {![string match $pattern $key]} continue
        if {$m in $there} { mol delete $m }
        dict unset Mols $key
    }
}

# Everything as it was. A step that fails does not keep the others from being done.
proc putback {} {
    variable Kept
    variable GLOW
    variable SURFACE
    variable Stuff
    variable Mols
    # (a molecule the user loaded or chose during the game stays the top one)
    set chosen [molinfo top]
    if {$chosen in [dict values $Mols]} { set chosen -1 }
    drop *
    if {$Kept eq ""} return
    set k $Kept
    set Kept ""
    foreach {id rgb} [dict get $k rgb] { catch { color change rgb $id {*}$rgb } }
    foreach {i c} [dict get $k colours] { catch { color Display $i $c } }
    foreach {p v} [dict get $k props] { catch { display $p $v } }
    catch { clips [dict get $k nearclip] [dict get $k farclip] }
    catch { fog [dict get $k cuestart] [dict get $k cueend] }
    foreach {i status pos} [dict get $k lights] {
        catch { light $i pos $pos }
        foreach word $status { catch { light $i $word } }
    }
    catch { axes location [dict get $k axes] }
    foreach m [list $GLOW $SURFACE {*}$Stuff] { if {$m in [material list]} { catch { material delete $m } } }
    set there [molinfo list]
    foreach {m on} [dict get $k drawn] {
        if {$m in $there && [molinfo $m get drawn] != $on} { if {$on} { mol on $m } else { mol off $m } }
    }
    foreach {m v} [dict get $k views] {
        if {$m in $there} { molinfo $m set {center_matrix rotate_matrix scale_matrix global_matrix} $v }
    }
    if {$chosen in $there} { mol top $chosen } elseif {[dict get $k top] in $there} { mol top [dict get $k top] }
    return ""
}

# A material of the game's own beside the two, gone at the end; a property this VMD does not
# know is left out.
proc stuff {name props} {
    variable Stuff
    if {$name ni [material list]} { material add $name copy Opaque }
    if {$name ni $Stuff} { lappend Stuff $name }
    foreach {p v} $props { catch { material change $p $name $v } }
    return $name
}
