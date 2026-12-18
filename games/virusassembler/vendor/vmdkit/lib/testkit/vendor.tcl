# vmdkit::vendor — a plugin's copy of one release of the kit (decision
# 0002): made from the release's tag, unchanged, with a VENDOR.json that
# names the release, the tag's commit and every file's SHA-256; declared in
# the plugin's pkgIndex.tcl; checked by the plugin's tests (a copy that was
# edited fails them). tools/vendor.tcl is its command line.
# docs/modules/vendor.md describes the commands.
#
# Files are deleted one at a time, by name, and only those a copy lists:
# never a folder by pattern.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::files 1.9
package require vmdkit::json 1.9

namespace eval ::vmdkit::vendor {
    namespace export {[a-z]*}
    namespace ensemble create
    # What a copy carries: what a plugin needs to run and to check its
    # nodes (lib, tools), the code from others (vendor), the licences and
    # what the release changed.
    variable parts {CHANGELOG.md LICENSE THIRD_PARTY.md lib pkgIndex.tcl tools vendor vmdkit.tcl}
    variable begin "# >>> VMDKit: the copy in vendor/vmdkit, declared by VMDKit's tools/vendor.tcl (run it again; do not edit)"
    variable end "# <<< VMDKit"
    # (the copy's own index read with dir set to the copy: its lines, as
    # they are, whatever they say)
    variable line {::apply {{dir} { source -encoding utf-8 [file join $dir pkgIndex.tcl] }} [file join $dir vendor vmdkit]}
    # what a computer adds to a folder by itself, never part of a copy
    variable litter {.DS_Store Thumbs.db desktop.ini}
}

# What a copy carries: the parts of the kit's folder.
proc ::vmdkit::vendor::parts {} { variable parts; return $parts }

# The files under a folder, as paths relative to it, sorted; what a
# computer adds by itself is left out.
proc ::vmdkit::vendor::_files {root {rel ""}} {
    variable litter
    set out {}
    foreach f [lsort [glob -nocomplain -tails -directory [file join $root {*}[file split $rel]] * .*]] {
        if {$f in {. ..} || $f in $litter} continue
        if {$rel eq ""} { set sub $f } else { set sub $rel/$f }
        set p [file join $root {*}[file split $sub]]
        if {[file type $p] eq "directory"} { lappend out {*}[_files $root $sub] } else { lappend out $sub }
    }
    return $out
}

# git, run in the kit's folder; its output, trimmed. Errors: GIT.
proc ::vmdkit::vendor::_git {kit call args} {
    if {[auto_execok git] eq ""} { ::vmdkit::fail {VENDOR GIT} $call "git is not installed here: a copy is made from a release's tag" }
    # (no conversion of line ends: the files as the commit holds them)
    if {[catch {exec git -C $kit -c core.autocrlf=false -c core.eol=lf {*}$args 2>@1} out]} {
        ::vmdkit::fail {VENDOR GIT} $call "git [lindex $args 0] in $kit: [string trim $out]"
    }
    return [string trim $out]
}

# A release of the kit, as its tag holds it: {version tag commit}. The tag
# is vX.Y.Z, annotated, on main (when the repository has main), and its
# vmdkit.tcl provides X.Y.Z. Errors: TAG, GIT.
proc ::vmdkit::vendor::release {kit tag} {
    set call "vmdkit vendor release"
    if {![regexp {^v([0-9]+\.[0-9]+\.[0-9]+)$} $tag -> version]} {
        ::vmdkit::fail {VENDOR TAG} $call "a release's tag is v and three numbers (v0.5.0), not \"$tag\""
    }
    if {![file isdirectory $kit]} { ::vmdkit::fail {VENDOR GIT} $call "there is no folder $kit" }
    _git $kit $call rev-parse --git-dir
    if {[catch {_git $kit $call rev-parse --verify --quiet refs/tags/$tag}]} {
        ::vmdkit::fail {VENDOR TAG} $call "the kit in $kit has no tag $tag: a copy is made from a release (git tag -l lists them)"
    }
    if {[_git $kit $call cat-file -t refs/tags/$tag] ne "tag"} {
        ::vmdkit::fail {VENDOR TAG} $call "$tag is not an annotated tag: a release is tagged with git tag -a (decision 0002)"
    }
    set commit [_git $kit $call rev-parse refs/tags/$tag^{commit}]
    if {![catch {_git $kit $call rev-parse --verify --quiet refs/heads/main}]} {
        if {[catch {_git $kit $call merge-base --is-ancestor $commit refs/heads/main}]} {
            ::vmdkit::fail {VENDOR TAG} $call "$tag is not on main: a release is a tag on main (decision 0002)"
        }
    }
    set base [_git $kit $call show $commit:vmdkit.tcl]
    if {![regexp -line {^package provide vmdkit ([0-9.]+)$} $base -> provided]} {
        ::vmdkit::fail {VENDOR TAG} $call "vmdkit.tcl at $tag does not say its version: is $kit the kit?"
    }
    if {$provided ne $version} {
        ::vmdkit::fail {VENDOR TAG} $call "$tag is not the release it names: its vmdkit.tcl provides $provided"
    }
    dict create version $version tag $tag commit $commit
}

# VENDOR.json of a copy, as data: format, version, vmdkit, tag, commit and
# files ({path bytes sha256} each). Errors: STATE (none, or not one).
proc ::vmdkit::vendor::_listing {copy call} {
    set f [file join $copy VENDOR.json]
    if {![file isfile $f]} { ::vmdkit::fail {VENDOR STATE} $call "there is no VENDOR.json in $copy" }
    if {[catch {::vmdkit::json parse [::vmdkit::files read_text $f]} doc]} {
        ::vmdkit::fail {VENDOR STATE} $call "VENDOR.json in $copy cannot be read: $doc"
    }
    if {[catch {dict get $doc format} format] || $format ne "vmdkit-vendor" || ![dict exists $doc files]} {
        ::vmdkit::fail {VENDOR STATE} $call "VENDOR.json in $copy is not a copy's listing (format vmdkit-vendor)"
    }
    foreach e [dict get $doc files] {
        if {[catch {dict get $e path}] || [catch {dict get $e sha256}]} {
            ::vmdkit::fail {VENDOR STATE} $call "VENDOR.json in $copy lists a file without its path or SHA-256"
        }
    }
    return $doc
}

# The problems of a copy's files: a sentence each; empty when every file is
# the release's.
proc ::vmdkit::vendor::_file_problems {copy doc} {
    set problems {}
    set listed {}
    set there {}
    foreach e [dict get $doc files] {
        set rel [dict get $e path]
        lappend listed $rel
        set p [file join $copy {*}[split $rel /]]
        if {![file isfile $p]} {
            lappend problems "vendor/vmdkit/$rel is missing"
        } else {
            lappend there $rel $p [dict get $e sha256]
        }
    }
    set digests [::vmdkit::files sha256_all [lmap {rel p want} $there { set p }]]
    foreach {rel p want} $there d $digests {
        if {$d ne $want} { lappend problems "vendor/vmdkit/$rel was edited" }
    }
    foreach rel [_files $copy] {
        if {$rel ne "VENDOR.json" && $rel ni $listed} { lappend problems "vendor/vmdkit/$rel is not part of the release" }
    }
    return $problems
}

# What VENDOR.json says of a plugin's copy: vmdkit (the release), tag,
# commit and files (how many). Errors: STATE.
proc ::vmdkit::vendor::about {plugin} {
    set doc [_listing [file join $plugin vendor vmdkit] "vmdkit vendor about"]
    dict create vmdkit [dict get $doc vmdkit] tag [dict get $doc tag] commit [dict get $doc commit] \
        files [llength [dict get $doc files]]
}

# The plugin's pkgIndex.tcl with the copy declared: its text, with the
# lines between the marks written again, or added at its end.
proc ::vmdkit::vendor::_declared {text call} {
    variable begin; variable end; variable line
    set block "$begin\n$line\n$end"
    set a [string first $begin $text]
    set b [string first $end $text]
    if {$a < 0 && $b < 0} { return "[string trimright $text \n]\n\n$block\n" }
    if {$a < 0 || $b < $a || [string first $begin $text [expr {$a + 1}]] >= 0} {
        ::vmdkit::fail {VENDOR INDEX} $call "pkgIndex.tcl's lines that declare the copy are broken (one mark, or two of one): mend them by hand, keeping the two marks around one line"
    }
    return "[string range $text 0 [expr {$a - 1}]]$block[string range $text [expr {$b + [string length $end]}] end]"
}

# What a folder holds, by name (not . and ..).
proc ::vmdkit::vendor::_entries {d} {
    lmap f [glob -nocomplain -tails -directory $d * .*] { if {$f in {. ..}} continue; set f }
}

# Delete a copy's files, one by one, by name: those its listing names (or
# the files given), then its folders, deepest first, once empty.
proc ::vmdkit::vendor::_remove {copy rels} {
    variable litter
    set dirs {}
    foreach rel $rels {
        set p [file join $copy {*}[split $rel /]]
        if {[file isfile $p]} { file delete -- $p }
        set d [file dirname $rel]
        while {$d ne "."} { lappend dirs $d; set d [file dirname $d] }
    }
    foreach d [concat [lsort -unique -decreasing $dirs] .] {
        if {$d eq "."} { set p $copy } else { set p [file join $copy {*}[file split $d]] }
        if {![file isdirectory $p]} continue
        foreach junk $litter { if {[file isfile [file join $p $junk]]} { file delete -- [file join $p $junk] } }
        if {![llength [_entries $p]]} { file delete -- $p }
    }
}

# Put a copy of release `tag` of the kit in folder `kit` into the plugin:
# <plugin>/vendor/vmdkit, its files as the tag's commit holds them, with
# VENDOR.json, declared in <plugin>/pkgIndex.tcl. A copy there before is
# replaced whole, when it is still the release it says. Returns {copy
# vmdkit tag commit files index}. Errors: NOPLUGIN, NOTACOPY, CHANGED, TAG,
# GIT, INDEX, IO; nothing is changed by a refused call.
proc ::vmdkit::vendor::copy {kit tag plugin} {
    set call "vmdkit vendor copy"
    variable parts
    set kit [file normalize $kit]
    set plugin [file normalize $plugin]
    set index [file join $plugin pkgIndex.tcl]
    if {![file isfile $index]} {
        ::vmdkit::fail {VENDOR NOPLUGIN} $call "$plugin has no pkgIndex.tcl: give the plugin's folder (tools/scaffold.tcl plugin makes one)"
    }
    if {$plugin eq $kit} { ::vmdkit::fail {VENDOR NOPLUGIN} $call "$plugin is the kit: a copy goes into a plugin" }
    set rel [release $kit $tag]
    set copy [file join $plugin vendor vmdkit]
    set old {}
    if {[file exists $copy]} {
        if {![file isdirectory $copy]} { ::vmdkit::fail {VENDOR NOTACOPY} $call "$copy is a file, not a copy of the kit: move it away" }
        if {![file isfile [file join $copy VENDOR.json]]} {
            if {[llength [_files $copy]]} {
                ::vmdkit::fail {VENDOR NOTACOPY} $call "$copy is there and is not a copy made by this tool (it has no VENDOR.json): move it away first"
            }
        } else {
            set doc [_listing $copy $call]
            set problems [_file_problems $copy $doc]
            if {[llength $problems]} {
                ::vmdkit::fail {VENDOR CHANGED} $call "the copy in $copy was changed since it was made ([join $problems {; }]): a fix goes into the kit. Put the copy back as it was (git checkout), or move it away, then make it again"
            }
            set old [concat [lmap e [dict get $doc files] { dict get $e path }] VENDOR.json]
        }
    }
    # the declaration, worked out before anything is written
    set text [_declared [::vmdkit::files read_text $index] $call]
    # the parts the tag has (a release before a part was made has not)
    set at [split [_git $kit $call ls-tree --name-only [dict get $rel commit]] \n]
    set have [lmap p $parts { if {$p ni $at} continue; set p }]
    if {[_git $kit $call ls-tree --name-only [dict get $rel commit] -- .gitattributes] ne ""} {
        ::vmdkit::fail {VENDOR TAG} $call "the kit at $tag has a .gitattributes: git archive could change files on the way (export-subst, export-ignore)"
    }
    set want [lsort [split [_git $kit $call ls-tree -r --name-only --full-tree [dict get $rel commit] -- {*}$have] \n]]
    # made beside the copy, then put in its place
    file mkdir [file join $plugin vendor]
    set new [file join $plugin vendor vmdkit.new-[pid]-[clock clicks]]
    file mkdir $new
    set made {}
    try {
        if {[catch {exec git -C $kit -c core.autocrlf=false -c core.eol=lf archive --format=tar [dict get $rel commit] -- {*}$have \
                | tar -xf - -C $new 2>@1} out]} {
            ::vmdkit::fail {VENDOR GIT} $call "git archive of $tag: [string trim $out]"
        }
        set made [lsort [_files $new]]
        if {$made ne $want} {
            ::vmdkit::fail {VENDOR GIT} $call "git archive of $tag gave other files than the commit holds"
        }
        set lines {}
        set paths [lmap f $made { file join $new {*}[split $f /] }]
        foreach f $made p $paths d [::vmdkit::files sha256_all $paths] {
            lappend lines "    \{\"path\": [::vmdkit::json str $f], \"bytes\": [file size $p], \"sha256\": \"$d\"\}"
        }
        set json "\{\n  \"format\": \"vmdkit-vendor\",\n  \"version\": 1,\n  \"vmdkit\": [::vmdkit::json str [dict get $rel version]],\n"
        append json "  \"tag\": [::vmdkit::json str $tag],\n  \"commit\": [::vmdkit::json str [dict get $rel commit]],\n"
        append json "  \"files\": \[\n[join $lines ,\n]\n  \]\n\}\n"
        ::vmdkit::files write_text [file join $new VENDOR.json] $json -note 0
        lappend made VENDOR.json
        set doc [_listing $new $call]
        if {[llength [_file_problems $new $doc]]} { ::vmdkit::fail {VENDOR IO} $call "the copy made in $new is not what its listing says" }
        # in its place: the old copy set aside, the new one renamed, then
        # the old one's files deleted
        if {[file exists $copy]} {
            set aside [file join $plugin vendor vmdkit.old-[pid]-[clock clicks]]
            file rename -- $copy $aside
            if {[catch {file rename -- $new $copy} err]} {
                file rename -- $aside $copy
                ::vmdkit::fail {VENDOR IO} $call "the copy could not be put in $copy: $err"
            }
        } else {
            file rename -- $new $copy
        }
    } on error {msg opts} {
        if {[file isdirectory $new]} { _remove $new [_files $new] }
        if {[lindex [dict get $opts -errorcode] 0] eq "VMDKIT"} { return -options $opts $msg }
        ::vmdkit::fail {VENDOR IO} $call "the copy could not be made in $copy: $msg"
    }
    # (the new copy is in place: an old one that cannot be deleted is said,
    # not an error)
    if {[info exists aside] && [catch {_remove $aside $old} err]} {
        ::vmdkit::log warning "vmdkit vendor copy: the copy before is left in $aside ($err): delete it by hand"
    }
    ::vmdkit::files write_text $index $text -replace 1 -note 0
    dict create copy $copy vmdkit [dict get $rel version] tag $tag commit [dict get $rel commit] \
        files [llength [dict get $doc files]] index $index
}

# The problems of a plugin's copy of the kit, a sentence each; empty when
# it is the release VENDOR.json names, unchanged (no file edited, missing
# or added) and declared in the plugin's pkgIndex.tcl. For the plugin's
# tests.
proc ::vmdkit::vendor::check {plugin} {
    variable begin; variable end; variable line
    set copy [file join $plugin vendor vmdkit]
    if {![file isdirectory $copy]} { return [list "there is no copy of VMDKit in vendor/vmdkit (VMDKit's tools/vendor.tcl makes one)"] }
    if {[catch {_listing $copy "vmdkit vendor check"} doc]} { return [list [string range $doc [string length "vmdkit vendor check: "] end]] }
    set problems [_file_problems $copy $doc]
    set index [file join $plugin pkgIndex.tcl]
    if {![file isfile $index]} {
        lappend problems "there is no pkgIndex.tcl: the copy is declared there"
    } else {
        set text [::vmdkit::files read_text $index]
        if {[string first "$begin\n$line\n$end" $text] < 0} {
            if {[string first $begin $text] < 0} {
                lappend problems "pkgIndex.tcl does not declare the copy (VMDKit's tools/vendor.tcl writes its lines)"
            } else {
                lappend problems "pkgIndex.tcl's lines that declare the copy were changed (VMDKit's tools/vendor.tcl writes them again)"
            }
        }
    }
    return $problems
}

package provide vmdkit::vendor 1.9.0
