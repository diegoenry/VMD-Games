# vmdkit::movie — movies from pictures, made by ffmpeg: a folder of the
# kit's for the frames (PNG files a plugin made: figures, VMD pictures made
# PNG), then the frames encoded as WebM (VP9), MP4 (H.264, yuv420p) or kept
# as PNG frames; a sequence alone, or layers (sequences and still pictures,
# each at its place and size, over a background: the panels of a movie of
# plots beside the 3D view). ffmpeg is found on the PATH or where it is
# usually installed, or is the program a plugin names (the user's setting:
# not trusted, so checked to be a file that runs and says it is ffmpeg);
# it is always run with arguments, never through a shell, its input empty.
# The movie is written beside its name and renamed into place when whole:
# a movie named is never left half written, and never written over a file
# the kit did not write, unless -replace 1. A run tells its progress
# (-progress) and asks whether to stop (-cancel); inside a coroutine (a
# job) it yields to the event loop while ffmpeg works. Needs no Tk. From
# DihedralView's movie.tcl. docs/modules/movie.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::files 1.9

namespace eval ::vmdkit::movie {
    # programs checked: path -> {stamp version} (version "" when it is not
    # ffmpeg), and each one's encoders: path -> text
    variable checked {}
    variable encoders {}
    variable formats {webm mp4 png}
    variable tmpn 0
    # how long a run waits between looks at ffmpeg's progress, in ms
    variable slice 20
    namespace export {[a-z]*}
    namespace ensemble create
}

# ffmpeg: -path (the program a plugin names; refused when it is not
# ffmpeg), else $FFMPEG_BIN, the PATH, then the usual places. "" when none
# is found. Returns the program.
proc ::vmdkit::movie::ffmpeg {args} {
    set call "vmdkit movie ffmpeg"
    set o [::vmdkit::opts MOVIE $call {-path ""} $args]
    set p [dict get $o -path]
    if {$p ne ""} {
        set p [::vmdkit::files::path $p]
        set v [_version $p]
        if {$v eq ""} { ::vmdkit::fail {MOVIE VALUE} $call "$p is not ffmpeg (a program that runs and says \"ffmpeg version\"): [_why $p]" }
        return $p
    }
    foreach c [_candidates] {
        if {[_version $c] ne ""} { return $c }
    }
    return ""
}
# The version an ffmpeg says ("9.0.1"): -path's, else the one found; ""
# when there is none.
proc ::vmdkit::movie::version {args} {
    set call "vmdkit movie version"
    set o [::vmdkit::opts MOVIE $call {-path ""} $args]
    set p [ffmpeg -path [dict get $o -path]]
    if {$p eq ""} { return "" }
    _version $p
}
proc ::vmdkit::movie::_candidates {} {
    set out {}
    if {[info exists ::env(FFMPEG_BIN)] && $::env(FFMPEG_BIN) ne ""} { lappend out $::env(FFMPEG_BIN) }
    set a [auto_execok ffmpeg]
    if {$a ne ""} { lappend out [lindex $a 0] }
    lappend out /opt/homebrew/bin/ffmpeg /usr/local/bin/ffmpeg /opt/local/bin/ffmpeg /usr/bin/ffmpeg /snap/bin/ffmpeg
    foreach v {ProgramFiles LOCALAPPDATA} {
        if {[info exists ::env($v)]} {
            lappend out [file join $::env($v) ffmpeg bin ffmpeg.exe] [file join $::env($v) Microsoft WinGet Links ffmpeg.exe]
        }
    }
    return $out
}
# The version a program says it is, as ffmpeg ("" when it is not a file
# that runs and says "ffmpeg version …"): run once, with arguments and an
# empty input, kept while the file is as it was.
proc ::vmdkit::movie::_version {p} {
    variable checked
    if {$p eq "" || ![file isfile $p] || ![file executable $p]} { return "" }
    set st [list [file mtime $p] [file size $p]]
    if {[dict exists $checked $p] && [lindex [dict get $checked $p] 0] eq $st} { return [lindex [dict get $checked $p] 1] }
    set v ""
    lassign [_say $p {-hide_banner -version}] code out
    regexp {^ffmpeg version (\S+)} $out -> v
    dict set checked $p [list $st $v [string range [string trim $out] 0 200]]
    return $v
}
# What a program says, run with arguments (no shell) and an empty input:
# {code output}, its errors in its output; one that does not end within ms
# is ended (a program named by a user may be anything).
proc ::vmdkit::movie::_say {p argv {ms 10000}} {
    if {[catch {open |[list $p {*}$argv << "" 2>@1] r} ch]} { return [list 1 $ch] }
    fconfigure $ch -blocking 0 -translation auto
    set out ""
    set t0 [clock milliseconds]
    set ended 1
    while {1} {
        append out [read $ch]
        if {[eof $ch]} break
        if {[clock milliseconds] - $t0 > $ms} {
            foreach x [pid $ch] { catch {_kill $x} }
            append out "\n(it did not end within [expr {$ms / 1000}] s)"
            set ended 0
            break
        }
        after 10
    }
    if {$ended} {
        fconfigure $ch -blocking 1
        set code [catch {close $ch}]
    } else {
        # (closed without waiting: a program killed may leave children of
        # its own holding the pipe — a script's last command under Linux's
        # sh, which does not exec it — and a blocking close waits for them)
        catch {close $ch}
        set code 1
    }
    list $code $out
}
proc ::vmdkit::movie::_why {p} {
    variable checked
    if {![file exists $p]} { return "there is no such file" }
    if {![file isfile $p]} { return "it is a folder" }
    if {![file executable $p]} { return "it is not a program (it cannot be run)" }
    if {[dict exists $checked $p]} {
        set said [lindex [dict get $checked $p] 2]
        if {$said eq ""} { return "it said nothing" }
        return "it said \"$said\""
    }
    return "it did not run"
}
proc ::vmdkit::movie::_encoders {ff} {
    variable encoders
    if {![dict exists $encoders $ff]} {
        lassign [_say $ff {-hide_banner -encoders}] code e
        if {$code} { set e "" }
        dict set encoders $ff $e
    }
    dict get $encoders $ff
}

# A new folder for a movie's frames, of the kit's own (VMDKIT_HOME/tmp):
# its frames are named by frame_file; discard deletes it. Returns it.
proc ::vmdkit::movie::folder {} {
    variable tmpn
    set d [file join [::vmdkit::files::home] tmp "movie-[pid]-[clock clicks]-[incr tmpn]"]
    file mkdir $d
    return $d
}
# The file of frame i (from 0) of a movie's frames in folder:
# frame_000000.png, frame_000001.png ….
proc ::vmdkit::movie::frame_file {folder i} {
    set call "vmdkit movie frame_file"
    if {[catch {::vmdkit::num::whole $i -min 0 -max 999999} n]} { ::vmdkit::fail {MOVIE USAGE} $call "a frame is a whole number from 0 to 999999, not \"$i\"" }
    file join [::vmdkit::files::path $folder] [format frame_%06d.png $n]
}
# The frames in a folder (frame_NNNNNN.png), in order.
proc ::vmdkit::movie::frames {folder} {
    set call "vmdkit movie frames"
    set folder [::vmdkit::files::path $folder]
    if {![file isdirectory $folder]} { ::vmdkit::fail {MOVIE IO} $call "there is no folder $folder" }
    set out {}
    foreach f [lsort [glob -nocomplain -types f -directory $folder frame_*.png]] {
        if {[regexp {^frame_[0-9]{6}\.png$} [file tail $f]]} { lappend out $f }
    }
    return $out
}
# Delete a folder of frames made by folder, and its frames, one by one: a
# folder the kit did not make is refused. Returns how many files went.
proc ::vmdkit::movie::discard {folder} {
    set call "vmdkit movie discard"
    set folder [file normalize [::vmdkit::files::path $folder]]
    set tmp [file normalize [file join [::vmdkit::files::home] tmp]]
    if {[file dirname $folder] ne $tmp || ![regexp {^movie-[0-9]+-[0-9-]+$} [file tail $folder]]} {
        ::vmdkit::fail {MOVIE VALUE} $call "$folder is not a folder of frames the kit made (vmdkit movie folder): it is left alone"
    }
    if {![file isdirectory $folder]} { return 0 }
    set n 0
    foreach f [glob -nocomplain -directory $folder -types {f hidden} *] { file delete -- $f; incr n }
    foreach f [glob -nocomplain -directory $folder -types f *] { file delete -- $f; incr n }
    if {[catch {file delete -- $folder} err]} { ::vmdkit::fail {MOVIE IO} $call "the folder $folder was not deleted: $err" }
    return $n
}

# Encode a movie, out: -frames folder (one sequence, of its frames' size)
# or -layers {{source x y ?w h?} …} (sources: a folder of frames, or one
# picture shown throughout; drawn in order over -background, each fitted
# into its box) with -size {w h}; -count frames (by default the most a
# sequence has); -fps; -format webm, mp4 or png (by default out's
# extension: .webm .mp4; png: out is a new folder of PNG frames); -path the
# ffmpeg; -progress a command prefix called with done total; -cancel a
# command prefix: true stops the run (an error {VMDKIT MOVIE CANCEL});
# -replace 1 over a file the kit did not write. Returns {file frames width
# height format codec}.
proc ::vmdkit::movie::encode {out args} {
    set call "vmdkit movie encode"
    variable formats
    set o [::vmdkit::opts MOVIE $call {-frames "" -layers {} -size {} -count "" -fps 15 -format "" -background white
        -path "" -progress "" -cancel "" -replace 0 -by ""} $args]
    set out [::vmdkit::files::path $out]
    # what it is asked: checked before anything runs
    set format [dict get $o -format]
    if {$format eq ""} {
        switch -- [string tolower [file extension $out]] {
            .webm { set format webm }
            .mp4 { set format mp4 }
            default { ::vmdkit::fail {MOVIE USAGE} $call "a movie is .webm or .mp4 (or give -format webm, mp4 or png), not \"[file tail $out]\"" }
        }
    } elseif {$format ni $formats} {
        ::vmdkit::fail {MOVIE USAGE} $call "-format is webm, mp4 or png, not \"$format\""
    }
    if {[catch {::vmdkit::num::whole [dict get $o -fps] -min 1 -max 240} fps]} { ::vmdkit::fail {MOVIE USAGE} $call "-fps is a whole number from 1 to 240, not \"[dict get $o -fps]\"" }
    foreach k {-progress -cancel} {
        if {![string is list [dict get $o $k]]} { ::vmdkit::fail {MOVIE USAGE} $call "$k is a command prefix" }
    }
    if {![string is boolean -strict [dict get $o -replace]]} { ::vmdkit::fail {MOVIE USAGE} $call "-replace is 1 or 0" }
    set bg [dict get $o -background]
    if {![regexp {^(#[0-9a-fA-F]{6}|[a-zA-Z]+)$} $bg]} { ::vmdkit::fail {MOVIE USAGE} $call "-background is a colour (white, #204060), not \"$bg\"" }
    set seq [dict get $o -frames]
    set layers [dict get $o -layers]
    if {($seq eq "") == ([llength $layers] == 0)} { ::vmdkit::fail {MOVIE USAGE} $call "give -frames (a folder of frames) or -layers, one of them" }
    # the inputs: {kind path x y w h n}, kind seq (frames) or still
    set inputs {}
    set W ""; set H ""
    if {$seq ne ""} {
        lassign [_source $call $seq] kind path n
        if {$kind ne "seq"} { ::vmdkit::fail {MOVIE USAGE} $call "-frames is a folder of frames (vmdkit movie folder), not a picture" }
        lassign [_png_size [lindex [frames $path] 0]] W H
        if {$W eq ""} { ::vmdkit::fail {MOVIE VALUE} $call "[file tail [lindex [frames $path] 0]] is not a PNG file" }
        lappend inputs [list seq $path 0 0 $W $H $n]
    } else {
        set size [dict get $o -size]
        if {[llength $size] != 2} { ::vmdkit::fail {MOVIE USAGE} $call "-layers need -size {width height} in pixels" }
        foreach v $size { if {[catch {::vmdkit::num::whole $v -min 2 -max 16384}]} { ::vmdkit::fail {MOVIE USAGE} $call "a size is a whole number of pixels, 2 to 16384, not \"$v\"" } }
        lassign [lmap v $size { ::vmdkit::num::whole $v }] W H
        foreach l $layers {
            if {[llength $l] ni {3 5}} { ::vmdkit::fail {MOVIE USAGE} $call "a layer is its pictures, x and y (and a width and height), not \"$l\"" }
            lassign $l src x y lw lh
            foreach v [list $x $y] { if {[catch {::vmdkit::num::whole $v -min 0 -max 16384}]} { ::vmdkit::fail {MOVIE USAGE} $call "a layer's place is whole pixels, 0 or more, not \"$v\"" } }
            lassign [_source $call $src] kind path n
            if {[llength $l] == 3} {
                if {$kind eq "seq"} { set first [lindex [frames $path] 0] } else { set first $path }
                lassign [_png_size $first] lw lh
                if {$lw eq ""} { ::vmdkit::fail {MOVIE VALUE} $call "[file tail $first] is not a PNG file" }
            } else {
                foreach v [list $lw $lh] { if {[catch {::vmdkit::num::whole $v -min 1 -max 16384}]} { ::vmdkit::fail {MOVIE USAGE} $call "a layer's size is whole pixels, 1 or more, not \"$v\"" } }
            }
            lappend inputs [list $kind $path [::vmdkit::num::whole $x] [::vmdkit::num::whole $y] [::vmdkit::num::whole $lw] [::vmdkit::num::whole $lh] $n]
        }
    }
    set most 0
    foreach in $inputs { if {[lindex $in 0] eq "seq"} { set most [expr {max($most, [lindex $in 6])}] } }
    set N [dict get $o -count]
    if {$N eq ""} {
        if {!$most} { ::vmdkit::fail {MOVIE USAGE} $call "layers of still pictures only: give -count, the movie's frames" }
        set N $most
    } elseif {[catch {::vmdkit::num::whole $N -min 1 -max 1000000} N]} {
        ::vmdkit::fail {MOVIE USAGE} $call "-count is a whole number of frames, 1 or more, not \"[dict get $o -count]\""
    }
    # (H.264 and VP9 in yuv420p want even sizes: one more pixel of the background)
    set ow $W; set oh $H
    if {$format ne "png"} { set ow [expr {$W + $W % 2}]; set oh [expr {$H + $H % 2}] }
    # where it goes: a file (or, for PNG frames, a new folder) the kit may write
    if {![file isdirectory [file dirname $out]]} { ::vmdkit::fail {MOVIE IO} $call "there is no folder [file dirname $out]" }
    if {$format eq "png"} {
        if {[file exists $out]} { ::vmdkit::fail [list MOVIE EXISTS $out] $call "$out is there already: PNG frames go to a new folder" }
    } else {
        set why [::vmdkit::files::may_replace $out]
        if {$why ne "" && ![dict get $o -replace]} { ::vmdkit::fail [list MOVIE EXISTS $out] $call $why }
        if {[file isdirectory $out]} { ::vmdkit::fail {MOVIE VALUE} $call "$out is a folder" }
    }
    set ff [ffmpeg -path [dict get $o -path]]
    if {$ff eq ""} { ::vmdkit::fail {MOVIE STATE} $call [_none] }
    set enc [_encoders $ff]
    switch -- $format {
        webm {
            if {[string match "*libvpx-vp9*" $enc]} {
                set codec {-c:v libvpx-vp9 -b:v 0 -crf 32 -deadline good -cpu-used 4 -row-mt 1}; set cname vp9
            } elseif {[string match "*libvpx *" $enc]} {
                set codec {-c:v libvpx -b:v 2M -crf 10 -deadline good -cpu-used 4}; set cname vp8
            } else {
                ::vmdkit::fail {MOVIE STATE} $call "this ffmpeg ($ff) has no VP9 or VP8 encoder: make an MP4, or install an ffmpeg with libvpx"
            }
            set mux [list -f webm -pix_fmt yuv420p -an]
        }
        mp4 {
            if {[string match "*libx264*" $enc]} {
                set codec {-c:v libx264 -preset medium -crf 20}; set cname h264
            } else {
                set codec {-c:v mpeg4 -q:v 3}; set cname mpeg4
            }
            set mux [list -f mp4 -pix_fmt yuv420p -movflags +faststart -an]
        }
        png { set codec {}; set cname png; set mux {} }
    }
    # the command: each input, the filter that lays them over the
    # background, the frames asked
    set argv [list -hide_banner -nostdin -loglevel error -y]
    set fc "color=c=[_colour $bg]:s=${ow}x${oh}:r=$fps:d=[format %.6f [expr {double($N) / $fps}]],format=rgba\[bg\]"
    set last bg
    set k 0
    foreach in $inputs {
        lassign $in kind path x y lw lh
        if {$kind eq "seq"} {
            lappend argv -f image2 -framerate $fps -start_number 0 -i [file join [string map {% %%} $path] frame_%06d.png]
        } else {
            # (one picture, its name never read as a pattern of frames)
            lappend argv -f image2 -pattern_type none -loop 1 -framerate $fps -i $path
        }
        # (fitted into its box, its shape kept, the rest transparent; the
        # crop catches a rounding pixel of the scale)
        append fc ";\[$k:v\]format=rgba,scale=$lw:$lh:force_original_aspect_ratio=decrease,crop='min(iw,$lw)':'min(ih,$lh)',pad=$lw:$lh:(ow-iw)/2:(oh-ih)/2:color=black@0\[s$k\]"
        append fc ";\[$last\]\[s$k\]overlay=$x:$y:format=auto\[o$k\]"
        set last o$k
        incr k
    }
    if {$format ne "png"} {
        append fc ";\[$last\]format=yuv420p\[out\]"
    } else {
        append fc ";\[$last\]format=rgb24\[out\]"
    }
    lappend argv -filter_complex $fc -map {[out]} -frames:v $N {*}$codec {*}$mux -progress pipe:1 -nostats
    set stem ".[file tail $out].vmdkit[pid][clock clicks]"
    if {$format eq "png"} {
        set tmp [file join [file dirname $out] $stem]
        file mkdir $tmp
        lappend argv -start_number 0 [file join [string map {% %%} $tmp] frame_%06d.png]
    } else {
        set tmp [file join [file dirname $out] $stem.$format]
        lappend argv $tmp
    }
    set errf [file join [::vmdkit::files::home] tmp "$stem.log"]
    file mkdir [file dirname $errf]
    set done 0
    try {
        _run $call $ff $argv $errf $N [dict get $o -progress] [dict get $o -cancel]
        if {$format eq "png"} {
            set made [lsort [glob -nocomplain -directory $tmp -types f frame_*.png]]
            if {[llength $made] != $N} { ::vmdkit::fail {MOVIE IO} $call "ffmpeg made [llength $made] frames, not $N" }
            file rename -- $tmp $out
            foreach f $made { ::vmdkit::files::wrote [file join $out [file tail $f]] -by [dict get $o -by] }
        } else {
            if {![file isfile $tmp] || [file size $tmp] == 0} { ::vmdkit::fail {MOVIE IO} $call "ffmpeg wrote no movie" }
            file rename -force -- $tmp $out
            ::vmdkit::files::wrote $out -by [dict get $o -by]
        }
        set done 1
    } finally {
        catch {file delete -- $errf}
        if {!$done} { _drop $tmp }
    }
    dict create file $out frames $N width $ow height $oh format $format codec $cname
}

# A movie's source: a folder of frames (contiguous from frame_000000.png,
# as ffmpeg reads them) or one picture: {seq folder n} or {still file 1}.
proc ::vmdkit::movie::_source {call src} {
    set p [::vmdkit::files::path $src]
    if {[file isdirectory $p]} {
        set fs [frames $p]
        if {![llength $fs]} { ::vmdkit::fail {MOVIE VALUE} $call "the folder $p has no frames (frame_000000.png …)" }
        set i 0
        foreach f $fs {
            if {[file tail $f] ne [format frame_%06d.png $i]} {
                ::vmdkit::fail {MOVIE VALUE} $call "the frames in $p are not one run from frame_000000.png: [format frame_%06d.png $i] is missing (ffmpeg would stop there)"
            }
            incr i
        }
        return [list seq $p [llength $fs]]
    }
    if {[file isfile $p]} { return [list still $p 1] }
    ::vmdkit::fail {MOVIE IO} $call "there is no folder or picture $p"
}
# A PNG's size from its header ({} when it is not one).
proc ::vmdkit::movie::_png_size {f} {
    if {[catch {open $f rb} fh]} { return {} }
    try { set head [read $fh 24] } finally { close $fh }
    if {[string range $head 0 7] ne "\x89PNG\r\n\x1a\n" || [string length $head] < 24} { return {} }
    binary scan [string range $head 16 23] II w h
    list $w $h
}
# A colour for ffmpeg: a name, or #rrggbb as 0xrrggbb.
proc ::vmdkit::movie::_colour {c} {
    if {[string index $c 0] eq "#"} { return 0x[string range $c 1 end] }
    return $c
}
proc ::vmdkit::movie::_none {} {
    return "ffmpeg was not found: movies need it. Install it (macOS: brew install ffmpeg; Linux: your package manager; Windows: winget install ffmpeg), or name it (-path, FFMPEG_BIN)"
}

# Run ffmpeg with its arguments (no shell, its input empty), its errors to
# errf, reading its progress (frame=N) as it comes: -progress hears done
# total, -cancel true stops it (the program ended, CANCEL). Between looks it
# waits a slice: in a coroutine it yields to the event loop meanwhile (a
# job), else it sleeps.
proc ::vmdkit::movie::_run {call ff argv errf N progress cancel} {
    variable slice
    if {[catch {open |[list $ff {*}$argv << "" 2> $errf] r} ch]} { ::vmdkit::fail {MOVIE IO} $call "ffmpeg did not start: $ch" }
    fconfigure $ch -blocking 0 -buffering line -translation auto
    set stopped 0
    try {
        while {1} {
            set got 0
            while {[gets $ch line] >= 0} {
                set got 1
                if {[regexp {^frame=\s*([0-9]+)} $line -> f]} { _tell $progress [expr {min($f, $N)}] $N }
            }
            if {[eof $ch]} break
            if {[llength $cancel] && [_asks $cancel]} {
                set stopped 1
                foreach p [pid $ch] { catch {_kill $p} }
                # (ffmpeg, told to end, first finishes its file: what it
                # leaves is dropped once it has ended, its output closed;
                # at most 5 s. Dropped sooner, a slow ffmpeg made the file
                # again after it: T-TOOL6)
                set t0 [clock milliseconds]
                while {1} {
                    catch {read $ch}
                    if {[eof $ch] || [clock milliseconds] - $t0 > 5000} break
                    if {[info coroutine] ne ""} {
                        after $slice [info coroutine]
                        yield
                    } else {
                        after $slice
                    }
                }
                break
            }
            if {!$got} {
                if {[info coroutine] ne ""} {
                    after $slice [info coroutine]
                    yield
                } else {
                    after $slice
                }
            }
        }
    } finally {
        if {[eof $ch]} {
            fconfigure $ch -blocking 1
            set closed [catch {close $ch} cerr]
        } else {
            # (stopped, or left by an error: ended, and closed without
            # waiting for what it may have left running, as _say does)
            if {!$stopped} { foreach p [pid $ch] { catch {_kill $p} } }
            catch {close $ch}
            set closed 1
            set cerr "ffmpeg was ended before it finished"
        }
    }
    if {$stopped} { throw {VMDKIT MOVIE CANCEL} "$call: stopped" }
    if {$closed} {
        set said ""
        catch {set said [string trim [::vmdkit::files::read_text $errf]]}
        if {$said eq ""} { set said [string trim $cerr] }
        ::vmdkit::fail {MOVIE IO} $call "ffmpeg failed: [string range $said 0 400]"
    }
    _tell $progress $N $N
}
proc ::vmdkit::movie::_tell {cmd done total} {
    if {![llength $cmd]} return
    if {[catch {{*}$cmd $done $total} err]} { ::vmdkit::log warning "vmdkit movie: its progress command failed: $err" }
}
proc ::vmdkit::movie::_asks {cmd} {
    if {[catch {{*}$cmd} r]} {
        ::vmdkit::log warning "vmdkit movie: its cancel command failed: $r"
        return 0
    }
    expr {[string is true -strict $r]}
}
proc ::vmdkit::movie::_kill {p} {
    if {$::tcl_platform(platform) eq "windows"} {
        exec taskkill /F /PID $p << ""
    } else {
        exec kill $p << ""
    }
}
# What a failed or stopped run left: its movie or its folder of frames.
proc ::vmdkit::movie::_drop {tmp} {
    if {[file isdirectory $tmp]} {
        foreach f [glob -nocomplain -directory $tmp -types f *] { catch {file delete -- $f} }
        catch {file delete -- $tmp}
    } elseif {[file exists $tmp]} {
        catch {file delete -- $tmp}
    }
}

package provide vmdkit::movie 1.9.0
