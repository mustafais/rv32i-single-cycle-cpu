# Preserve OpenLane's standard-cell rails and upper-layer power mesh.
source $::env(SCRIPTS_DIR)/openroad/common/pdn_cfg.tcl

# SRAM22 exposes vdd/vss on met2, while the default macro grid connects
# only met4 to met5. Add stacked vias from SRAM power pins to met4.
add_pdn_connect -grid macro -layers {met2 met4}
