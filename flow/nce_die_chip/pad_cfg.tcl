# Pad-ring placement for nce_die_chip_top (gate G-02).
# Derived from the LibreLane 3.0.17 default pad_cfg.tcl
# (Apache-2.0, Copyright 2025 LibreLane Contributors) with one
# change, marked ALIGN below: after filler placement and before
# connect_by_abutment, each side row is shifted so its inner edge
# aligns with the corner cell inner edge. The corner cell
# (200 x 204 um) rail stubs are offset +6.035 um (south/north
# rows) and +2.035 um (east/west columns) from the pad rail
# offsets (pad height 197.965 um; 204 - 197.965 = 6.035,
# 200 - 197.965 = 2.035), so placing rows and corners at the
# same PAD_EDGE_SPACING misaligns every ring rail at the corners
# and shorts the corner VSSIO stub into the VCCHIB rail
# (run dieA_padring10, LVS 59). Shifting rows inward by those
# amounts aligns rail intervals and removes the short. Ring
# rails remain per-side segments: the corner overlay does not
# extend rails to the row ends, so no corner continuity is
# claimed; the wrapper models rails per side to match.
#
# Second change, marked PDN straps below: met3 straps joining
# each side's VCCD/VSSD ring rail to the PDN grid, since
# -connect_to_pads drew no pad straps (run dieA_padring15).
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

source $::env(SCRIPTS_DIR)/openroad/common/set_global_connections.tcl
set_global_connections

puts "\[INFO\] Generating padring…"

set block [ord::get_db_block]
set units [$block getDefUnits]

# Pad Placement Algorithm
#
# For all sides:
#
# 1. Sum up all pad widths for the side
# 2. If that value is larger than the side, throw an error
# 3. Subtract that value from the side width
# 4. Divide this value with the number of pads for this side + 1
# 5. Round this value to the minimum site width (this is the spacing between pads)
# 6. Multiply this value with the number of pads for this side minus one, subtract this value from the side width
# 7. Divide this value by two, this is the spacing from pads to corners
# 8. Throw an error if this spacing is not a multiple of the minimum site width

set DIE_HEIGHT [expr {[lindex $::env(DIE_AREA) 3] - [lindex $::env(DIE_AREA) 1]}]
set DIE_WIDTH [expr {[lindex $::env(DIE_AREA) 2] - [lindex $::env(DIE_AREA) 0]}]

# Get pad and corner site
set pad_site [pad::find_site $::env(PAD_SITE_NAME)]
set pad_corner_site [pad::find_site $::env(PAD_CORNER_SITE_NAME)]

if { $pad_site == "NULL" } {
    puts stderr "\[ERROR\] No pad site $::env(PAD_SITE_NAME) found."
    exit 1
}

if { $pad_corner_site == "NULL" } {
    puts stderr "\[ERROR\] No pad corner site $::env(PAD_CORNER_SITE_NAME) found."
    exit 1
}

if { [$pad_site getClass] != "PAD" } {
    puts stderr "\[ERROR\] Wrong class for pad site $::env(PAD_SITE_NAME): [$pad_site getClass] (expected PAD)."
    exit 1
}

if { [$pad_corner_site getClass] != "PAD" } {
    puts stderr "\[ERROR\] Wrong class for pad corner site $::env(PAD_CORNER_SITE_NAME): [$pad_corner_site getClass] (expected PAD)."
    exit 1
}

set pad_site_width [expr double([$pad_site getWidth]) / $units]
set pad_site_height [expr double([$pad_site getHeight]) / $units]

set pad_corner_site_width [expr double([$pad_corner_site getWidth]) / $units]
set pad_corner_site_height [expr double([$pad_corner_site getHeight]) / $units]

puts "\[INFO\] $::env(PAD_SITE_NAME): $pad_site_width μm by $pad_site_height μm"
puts "\[INFO\] $::env(PAD_CORNER_SITE_NAME): $pad_corner_site_width μm by $pad_corner_site_height μm"

# Make IO sites
make_io_sites \
    -horizontal_site $::env(PAD_SITE_NAME) \
    -vertical_site $::env(PAD_SITE_NAME) \
    -corner_site $::env(PAD_CORNER_SITE_NAME) \
    -offset $::env(PAD_EDGE_SPACING)

set sides {PAD_SOUTH PAD_EAST PAD_NORTH PAD_WEST}
set vertical_sides [list PAD_EAST PAD_WEST]
set horizontal_sides [list PAD_SOUTH PAD_NORTH]
set row_names [dict create PAD_SOUTH IO_SOUTH PAD_EAST IO_EAST PAD_NORTH IO_NORTH PAD_WEST IO_WEST]

foreach side $sides {
    puts "Placing pads for $side…"
    set sum_of_cell_widths 0
    
    foreach inst_name $::env($side) {
        if { [set inst [$block findInst $inst_name]] == "NULL" } {
            puts stderr "\[ERROR\] No instance $inst_name found."
            exit 1
        }
        set master_name [[$inst getMaster] getName]
        
        # Convert to micrometer
        set width  [expr [[$inst getMaster] getWidth] / $units]
        set height [expr [[$inst getMaster] getHeight] / $units]
        
        puts "$master_name: $width $height"
        incr sum_of_cell_widths $width
    }

    puts "The sum of cell widths for $side: $sum_of_cell_widths"
    
    # Get the available space for the side
    set side_width 0
    if {[lsearch -exact $horizontal_sides $side] >= 0} {
        set horizontal_side_width [expr ($DIE_WIDTH - $::env(PAD_EDGE_SPACING) * 2 - $pad_corner_site_width * 2)]
        puts "horizontal_side_width: $horizontal_side_width"
        set side_width $horizontal_side_width
    }
    if {[lsearch -exact $vertical_sides $side] >= 0} {
        set vertical_side_width [expr ($DIE_HEIGHT - $::env(PAD_EDGE_SPACING) * 2 - $pad_corner_site_height * 2)]
        puts "vertical_side_width: $vertical_side_width"
        set side_width $vertical_side_width
    }
    
    if {$sum_of_cell_widths > $side_width} {
        puts "\[Error\] Sum of cell widths for $side is larger than the width of this side."
        exit 1
    }

    set space_for_fill [expr $side_width - $sum_of_cell_widths]
    puts "space_for_fill: $space_for_fill"

    set space_between_pads [expr $space_for_fill / ([llength $::env($side)] + 1)]
    puts "space_between_pads: $space_between_pads"
    
    # Round to minimum site width (min. filler)
    set space_between_pads_min_filler [expr round(floor($space_between_pads / $pad_site_width) * $pad_site_width * 1000) / 1000]
    puts "space_between_pads_min_filler: $space_between_pads_min_filler"

    # The spacing for the pads on the side (the remaining space)
    set space_side [expr round(($space_for_fill - $space_between_pads_min_filler * ([llength $::env($side)] - 1)) / 2 * 1000) / 1000]
    
    if { $space_side != round(floor($space_side / $pad_site_width) * $pad_site_width * 1000) / 1000 } {
        puts "\[Error\] The remaining area for the pads on the side ($space_side) is not divisible by the minimum site width (minimum filler: $pad_site_width)."
        exit 1
    }
    
    # Get the start position for each side
    set cur_pos 0.0
    if {[lsearch -exact $horizontal_sides $side] >= 0} {
        set cur_pos [expr $cur_pos + $space_side + $::env(PAD_EDGE_SPACING) + $pad_corner_site_width]
    }
    if {[lsearch -exact $vertical_sides $side] >= 0} {
        set cur_pos [expr $cur_pos + $space_side + $::env(PAD_EDGE_SPACING) + $pad_corner_site_height]
    }
    
    # For all instances
    foreach inst_name $::env($side) {
        if { [set inst [$block findInst $inst_name]] == "NULL" } {
            puts stderr "\[ERROR\] No instance $instance_name found."
            exit 1
        }
        set master_name [[$inst getMaster] getName]
        
        # Convert to micrometer
        set width  [expr [[$inst getMaster] getWidth] / $units]
        set height [expr [[$inst getMaster] getHeight] / $units]
        
        # Place the pads        
        place_pad -row [dict get $row_names $side] -location $cur_pos $inst_name -master $master_name
        
        # Increment current position
        set cur_pos [expr $cur_pos + $space_between_pads_min_filler + $width]
    }
}

puts "\[INFO\] Placing corner cells…"

# Place corner cells
place_corners $::env(PAD_CORNER)

puts "\[INFO\] Placing filler cells…"

# Place filler cells
place_io_fill -row IO_NORTH {*}$::env(PAD_FILLERS)
place_io_fill -row IO_SOUTH {*}$::env(PAD_FILLERS)
place_io_fill -row IO_WEST {*}$::env(PAD_FILLERS)
place_io_fill -row IO_EAST {*}$::env(PAD_FILLERS)


# ALIGN: shift side rows inward to corner inner-edge alignment
# (see header). South/north rows move 6.035 um, east/west
# columns 2.035 um, in DBU via getLocation/setLocation.
puts "\[INFO\] Aligning pad rows to corner inner edges…"
set align_shift [dict create \
    PAD_SOUTH {0 6035} PAD_NORTH {0 -6035} \
    PAD_WEST {2035 0} PAD_EAST {-2035 0}]
set align_fill_prefix [dict create \
    PAD_SOUTH IO_FILL_IO_SOUTH_ PAD_NORTH IO_FILL_IO_NORTH_ \
    PAD_WEST IO_FILL_IO_WEST_ PAD_EAST IO_FILL_IO_EAST_]
foreach side $sides {
    lassign [dict get $align_shift $side] dx dy
    set names $::env($side)
    foreach inst [$block getInsts] {
        set iname [$inst getName]
        if {[string match "[dict get $align_fill_prefix $side]*" $iname]} {
            lappend names $iname
        }
    }
    foreach iname $names {
        set inst [$block findInst $iname]
        if {$inst == "NULL"} {
            puts stderr "\[ERROR\] ALIGN: no instance $iname"
            exit 1
        }
        lassign [$inst getLocation] x y
        # Pads/fillers are FIRM after placement; origin change
        # needs PLACED status first (ODB-0359).
        $inst setPlacementStatus "PLACED"
        $inst setLocation [expr {$x + $dx}] [expr {$y + $dy}]
        $inst setPlacementStatus "FIRM"
    }
    puts "ALIGN $side: shifted [llength $names] instances by ($dx, $dy) DBU"
}


# VSSIO inner-corner straps: met4 squares overlapping the
# south/north VSSIO inner-edge bar and the east/west bar at
# each inner corner (see wrapper generator comment). Added
# as special wires on the vssio_ring net before abutment
# connection so DEF/GDS carry them as routed shapes.
puts "\[INFO\] Adding VSSIO inner-corner straps…"
set vssio_net [$block findNet vssio_ring]
if {$vssio_net == "NULL"} {
    puts stderr "\[ERROR\] no vssio_ring net for straps"
    exit 1
}
set tech [ord::get_db_tech]
set met4 [$tech findLayer met4]
set met5 [$tech findLayer met5]
foreach box {
    {215000 219000 225000 229000}
    {2188000 219000 2198000 229000}
    {2188000 2195000 2198000 2205000}
    {215000 2195000 225000 2205000}
} {
    lassign $box x1 y1 x2 y2
    # met4 and met5: both rail bars point-touch at the
    # inner corner; a met4-only strap left 8x m5.1 +
    # 11x m5.2 at the corners in run dieA_padring11.
    foreach layer [list $met4 $met5] {
        set swire [odb::dbSWire_create $vssio_net ROUTED]
        odb::dbSBox_create $swire $layer $x1 $y1 $x2 $y2 PADRING
    }
}

puts "VSSIO straps added"

# Core PDN straps: met3 straps from each side's VCCD/VSSD ring
# rail segment to the first PDN grid strap inside the core
# edge (south: VCCD met5 strap centre y=266.89 um, VSSD
# y=270.19 um, mirrored on the other sides). Without these the
# power pads are dead w.r.t. the core. PDN_CORE_RING with
# -connect_to_pads was tried first (run dieA_padring15): it
# drew the ring but no pad straps, and check_power_grid
# reported every rail shape unconnected, with and without
# straps landing on the ring. Met3 is the crossing layer: filler cells carry
# only met4/met5 rail pins, so a met3 strap in a filler gap
# crosses every ring rail without touching it, and via-stack
# landings (met3/met4/met5, 8x3 um, long axis along the rail)
# connect only at the target rail and at the grid strap.
# check_power_grid still reports the pad segments and much
# of the grid unconnected (run dieA_padring15, ~19700
# violations per net, deferred by the flow): its LEF view
# segments the ring rail at GPIO pin shapes and does not
# join the strap/bar geometry into the grid component.
# Continuous met4/met5 rail bars were also tried and did
# not change the verdict, so they were removed. The join
# proof is Magic extraction + LVS against the common-net
# wrapper model, not PSM. Two
# straps per net per side, in filler-gap centres clear of pad
# edges. Positions are placer-deterministic for the frozen
# allocation; recompute if the allocation changes.
proc make_strap_via {name bottom cut top cut_size cut_spacing rows cols enclosure} {
    set block [ord::get_db_block]
    set tech [ord::get_db_tech]
    set via [odb::dbVia_create $block $name]
    set params [odb::dbViaParams]
    $params setBottomLayer [$tech findLayer $bottom]
    $params setCutLayer [$tech findLayer $cut]
    $params setTopLayer [$tech findLayer $top]
    $params setXCutSize $cut_size
    $params setYCutSize $cut_size
    $params setXCutSpacing $cut_spacing
    $params setYCutSpacing $cut_spacing
    $params setNumCutRows $rows
    $params setNumCutCols $cols
    $params setXBottomEnclosure $enclosure
    $params setYBottomEnclosure $enclosure
    $params setXTopEnclosure $enclosure
    $params setYTopEnclosure $enclosure
    $via setViaParams $params
    return $via
}
set ::strap_via3_h [make_strap_via strap_via3_h met3 via3 met4 200 200 1 4 100]
set ::strap_via3_v [make_strap_via strap_via3_v met3 via3 met4 200 200 4 1 100]
set ::strap_via4_h [make_strap_via strap_via4_h met4 via4 met5 800 800 1 3 400]
set ::strap_via4_v [make_strap_via strap_via4_v met4 via4 met5 800 800 3 1 400]

proc pdn_strap {net_name vertical pos rail ring} {
    set block [ord::get_db_block]
    set tech [ord::get_db_tech]
    set net [$block findNet $net_name]
    if {$net == "NULL"} {
        puts stderr "\[ERROR\] no $net_name net for PDN strap"
        exit 1
    }
    set swire [odb::dbSWire_create $net ROUTED]
    # Strap body on met3, 4 um wide, rail centre to ring centre.
    if {$vertical} {
        odb::dbSBox_create $swire [$tech findLayer met3] \
            [expr {$pos - 2000}] [expr {min($rail, $ring)}] \
            [expr {$pos + 2000}] [expr {max($rail, $ring)}] STRIPE
    } else {
        odb::dbSBox_create $swire [$tech findLayer met3] \
            [expr {min($rail, $ring)}] [expr {$pos - 2000}] \
            [expr {max($rail, $ring)}] [expr {$pos + 2000}] STRIPE
    }
    # Via-stack landings at rail and ring centres.
    foreach centre [list $rail $ring] {
        foreach layer {met3 met4 met5} {
            if {$vertical} {
                odb::dbSBox_create $swire [$tech findLayer $layer] \
                    [expr {$pos - 4000}] [expr {$centre - 1500}] \
                    [expr {$pos + 4000}] [expr {$centre + 1500}] STRIPE
            } else {
                odb::dbSBox_create $swire [$tech findLayer $layer] \
                    [expr {$centre - 1500}] [expr {$pos - 4000}] \
                    [expr {$centre + 1500}] [expr {$pos + 4000}] STRIPE
            }
        }
        # Via stacks as block vias: dbSBox cut-layer shapes
        # are dropped by streamout (run dieA_padring15: no
        # via3/via4 geometry at the landings in GDS, LVS
        # extraction kept the four ring segments separate
        # from the core nets). Block vias export as DEF via
        # instances and stream out as cut geometry.
        if {$vertical} {
            odb::dbSBox_create $swire $::strap_via3_h $pos $centre STRIPE
            odb::dbSBox_create $swire $::strap_via4_h $pos $centre STRIPE
        } else {
            odb::dbSBox_create $swire $::strap_via3_v $centre $pos STRIPE
            odb::dbSBox_create $swire $::strap_via4_v $centre $pos STRIPE
        }
    }
}
# South (vertical straps): rail centres y VCCD 35210, VSSD 67910;
# first grid strap centres y VCCD 266890, VSSD 270190 (DBU).
foreach pos {407000 1280000} { pdn_strap VCCD 1 $pos 35210 266890 }
foreach pos {841000 1862000} { pdn_strap VSSD 1 $pos 67910 270190 }
# North: rail centres y VCCD 2388790, VSSD 2356090;
# last grid strap centres y VCCD 2105050, VSSD 2108350.
foreach pos {421000 1372000} { pdn_strap VCCD 1 $pos 2388790 2105050 }
foreach pos {894000 1840000} { pdn_strap VSSD 1 $pos 2356090 2108350 }
# West (horizontal straps): rail centres x VCCD 31210, VSSD 63910;
# first grid strap centres x VCCD 266560, VSSD 269860.
foreach pos {470000 1400000} { pdn_strap VCCD 0 $pos 31210 266560 }
foreach pos {843000 1773000} { pdn_strap VSSD 0 $pos 63910 269860 }
# East: rail centres x VCCD 2381790, VSSD 2349090;
# last grid strap centres x VCCD 2109760, VSSD 2113060.
foreach pos {397000 1216000} { pdn_strap VCCD 0 $pos 2381790 2109760 }
foreach pos {804000 1779000} { pdn_strap VSSD 0 $pos 2349090 2113060 }
puts "PDN straps added"


puts "\[INFO\] Connecting ring signals…"

# Connect the ring signals
connect_by_abutment

# Place bondpads (if needed)
if { [info exists ::env(PAD_BONDPAD_NAME)] } {
    puts "\[INFO\] Placing bondpads…"
    
    foreach side $sides {
        foreach inst_name $::env($side) {
            if { [set inst [$block findInst $inst_name]] == "NULL" } {
                puts stderr "\[ERROR\] No instance $inst_name found."
                exit 1
            }
            set master_name [[$inst getMaster] getName]

            dict for {master_regex offset} $::env(PAD_BONDPAD_OFFSETS) {
                set offset_x [lindex $offset 0]
                set offset_y [lindex $offset 1]
                
                if {[regexp $master_regex $master_name match]} {
                    puts "\[INFO\] Placing bondpad $::env(PAD_BONDPAD_NAME) for $inst_name of type $master_name at offset ($offset_x, $offset_y)…"
                    place_bondpad -bond $::env(PAD_BONDPAD_NAME) $inst_name -offset [list $offset_x $offset_y]
                }
            }
        }
    }
}

# Place io terminals (if needed)
if { [info exists ::env(PAD_PLACE_IO_TERMINALS)] } {
    puts "\[INFO\] Placing I/O terminals…"
    
    foreach side $sides {
        foreach inst_name $::env($side) {
            if { [set inst [$block findInst $inst_name]] == "NULL" } {
                puts stderr "\[ERROR\] No instance $inst_name found."
                exit 1
            }
            set master_name [[$inst getMaster] getName]
    
            # Try to find the master in PAD_PLACE_IO_TERMINALS
            foreach master_pin $::env(PAD_PLACE_IO_TERMINALS) {
            
                # Split the master name and the pin name
                set parts [split $master_pin /]
                set check_master_name [lindex $parts 0]
                set pin_name [lindex $parts 1]
                
                # Found a match, place the terminal
                if {$master_name == $check_master_name} {
                    place_io_terminals $inst_name/$pin_name
                    break
                }
            }
        }
    }
}

# Remove io rows to avoid causing confusion with the other tools
puts "\[INFO\] Removing I/O rows…"
remove_io_rows
