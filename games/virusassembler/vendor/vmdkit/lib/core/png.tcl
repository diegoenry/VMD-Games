# vmdkit::png — a picture made PNG, with no Tk. VMD writes no PNG (its
# renderers write PPM, TGA or BMP), the window layer's conversion needs Tk
# (vmdkit figure png), and a VMD in text mode has none; a model, and a
# client of the Model Context Protocol, take PNG. So: the pixels read from
# a PPM (P6) or an uncompressed TGA, and written as PNG with Tcl's own
# zlib. From VMDAgent (lib/png.tcl, 0.1.0: _png_bytes, _pixels, _png_of),
# where it was written first (decision 0024). docs/modules/png.md describes
# the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::files 1.9

namespace eval ::vmdkit::png {
    namespace export {[a-z]*}
    namespace ensemble create
}

# One chunk of a PNG: its length, its type, its data, and their CRC.
proc ::vmdkit::png::_chunk {type data} {
    return "[binary format I [string length $data]]$type$data[binary format I [zlib crc32 $type$data]]"
}

# A PNG's bytes from pixels: `rgb` holds width × height × 3 bytes, the top
# row first, red, green, blue. Each row goes unfiltered (a 0 before it).
proc ::vmdkit::png::encode {width height rgb} {
    set call "vmdkit png encode"
    foreach {word v} [list width $width height $height] {
        if {![string is integer -strict $v] || $v < 1} {
            ::vmdkit::fail {PNG VALUE} $call "the $word is a whole number of 1 or more, not \"$v\""
        }
    }
    set stride [expr {$width * 3}]
    if {[string length $rgb] != $stride * $height} {
        ::vmdkit::fail {PNG VALUE} $call "the pixels are not $width × $height × 3 bytes"
    }
    set rows ""
    for {set y 0} {$y < $height} {incr y} {
        append rows \x00 [string range $rgb [expr {$y * $stride}] [expr {($y + 1) * $stride - 1}]]
    }
    set out "\x89PNG\r\n\x1a\n"
    append out [_chunk IHDR [binary format IIccccc $width $height 8 2 0 0 0]]
    append out [_chunk IDAT [zlib compress $rows]]
    append out [_chunk IEND ""]
    return $out
}

# The pixels of a picture's bytes: {width height rgb}, the top row first.
# A PPM of raw bytes (P6, 255 the most), or a TGA of true colour, not
# compressed, 24 or 32 bits a pixel (its alpha dropped). Anything else is
# refused. -name: what the messages call the picture (a file's name).
proc ::vmdkit::png::pixels {bytes args} {
    set call "vmdkit png pixels"
    _pixels $call $bytes [dict get [::vmdkit::opts PNG $call {-name "the picture"} $args] -name]
}
proc ::vmdkit::png::_pixels {call bytes name} {
    if {[string range $bytes 0 1] eq "P6"} {
        if {![regexp -indices {\AP6(?:\s+|#[^\n]*\n)+([0-9]+)(?:\s+|#[^\n]*\n)+([0-9]+)(?:\s+|#[^\n]*\n)+([0-9]+)\s} [string range $bytes 0 255] all w h most]} {
            ::vmdkit::fail {PNG VALUE} $call "$name is a PPM whose header cannot be read"
        }
        set width [scan [string range $bytes {*}$w] %d]
        set height [scan [string range $bytes {*}$h] %d]
        if {[string range $bytes {*}$most] ne "255"} { ::vmdkit::fail {PNG VALUE} $call "$name is a PPM of more than a byte a colour: not read here" }
        set from [expr {[lindex $all 1] + 1}]
        set rgb [string range $bytes $from [expr {$from + $width * $height * 3 - 1}]]
        if {$width < 1 || $height < 1 || [string length $rgb] != $width * $height * 3} { ::vmdkit::fail {PNG VALUE} $call "$name is a PPM cut short" }
        return [list $width $height $rgb]
    }
    if {[string length $bytes] >= 18 && [binary scan $bytes cucucux9susucucu idlen maptype kind width height bits about] == 7
        && $kind == 2 && $maptype == 0 && ($bits == 24 || $bits == 32)} {
        set px [expr {$bits / 8}]
        set from [expr {18 + $idlen}]
        set data [string range $bytes $from [expr {$from + $width * $height * $px - 1}]]
        if {$width < 1 || $height < 1 || [string length $data] != $width * $height * $px} { ::vmdkit::fail {PNG VALUE} $call "$name is a TGA cut short" }
        # blue, green, red (and alpha) to red, green, blue
        if {$px == 3} {
            set data [regsub -all {(.)(.)(.)} $data {\3\2\1}]
        } else {
            set data [regsub -all {(.)(.)(.).} $data {\3\2\1}]
        }
        # its rows come bottom first unless bit 5 of its last header byte says top
        if {!($about & 32)} {
            set stride [expr {$width * 3}]
            set flipped ""
            for {set y [expr {$height - 1}]} {$y >= 0} {incr y -1} {
                append flipped [string range $data [expr {$y * $stride}] [expr {($y + 1) * $stride - 1}]]
            }
            set data $flipped
        }
        return [list $width $height $data]
    }
    ::vmdkit::fail {PNG VALUE} $call "$name is neither a PPM (P6) nor an uncompressed TGA: it cannot be made PNG here"
}

# A picture file VMD wrote (PPM or TGA), as a PNG's bytes: {width height
# png}. The file is read, never changed: the caller writes the bytes where
# they go (vmdkit files write_bytes).
proc ::vmdkit::png::convert {f} {
    set call "vmdkit png convert"
    lassign [_pixels $call [::vmdkit::files::read_bytes $f] [file tail $f]] width height rgb
    list $width $height [encode $width $height $rgb]
}

package provide vmdkit::png 1.9.0
