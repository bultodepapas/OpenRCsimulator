extends "res://tests/avanti_rudder_base.gd"
const AD := preload("res://physics/aircraft_data.gd")
const WingRates := preload("res://tests/wing_rate_terms.gd")
var checks := 0
var failures := 0

func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _initialize() -> void:
	var loaded:=AD.load_file(data_path)
	check("aircraft loads",loaded.ok)
	var model:Dictionary=loaded.model
	# The fuselage carries -0.02 of the yaw damping; the wing's drag share is -0.005.
	var wing:=WingRates.in_stability_axes(model,model.start_speed,-0.02)
	check("wing yaw damping about the CG matches its physical build-up",absf(wing.cnr+0.005)<1e-6)
	check("wing roll from yaw rate is CL/4",absf(wing.clr-wing.cl/4.0)<1e-6)
	# NASA TN D-6800 fig. 6.4.1-1: -0.039 to -0.070 per CL for aspect ratios 4 to 10; tilted lift alone gives -0.125.
	check("wing yaw from roll rate includes induced drag",wing.cnp/wing.cl>-0.08 and wing.cnp/wing.cl<-0.035)
	for pair in [[29.0,0.5],[45.0,0.5],[60.0,0.5],[45.0,-0.5],[45.0,1.0]]:
		var result:=run_case(pair[0],pair[1])
		check("complete finite yaw pulse/release",result.completed)
		check("no counter-command or servo reversal on release",result.command_opposite<1e-12 and result.rudder_opposite<1e-8)
		check("pitch and roll channels remain neutral",result.unwanted_command==0.0)
		check("release rebound is bounded",absf(result.return_yaw_rate)<(14.0 if absf(pair[1])==0.5 else 38.0))
		check("sideslip oscillation decays",result.late_beta<0.5)
	print("AV-17-R3 yaw flight: %d checks, %d failed"%[checks,failures])
	quit(0 if failures==0 else 1)
