# This game's folder, then what every suite starts with (the repository's tests/setup.tcl).
namespace eval ::plugintest { variable root [file dirname [file dirname [file normalize [info script]]]] }
source -encoding utf-8 [file join [file dirname [file dirname $::plugintest::root]] tests setup.tcl]
