class_name SimSetup
extends RefCounted

## Wires the simulation for play: which systems exist and what a fresh or
## loaded world needs before commands run.


static func install() -> void:
	Sim.clear_systems()
	Sim.register_system(ItemsSystem.new())
	Sim.register_system(CitizenSystem.new())
	Sim.register_system(JobSystem.new())
	Sim.register_system(NatureSystem.new())
	Sim.register_system(WorkshopSystem.new())
	Sim.register_system(ConstructionSystem.new())
	Sim.register_system(WeatherSystem.new())
	Sim.register_system(IrrigationSystem.new())
	Sim.register_system(FarmSystem.new())
	Sim.register_system(FoodSystem.new())
	Sim.register_system(KnowledgeSystem.new())
	Sim.register_system(VillageSystem.new())
	Sim.register_system(ForageSystem.new())
	Sim.register_system(SocialSystem.new())
	Sim.register_system(CrimeSystem.new())
	Sim.register_system(DangerSystem.new())


## Call after new_world() or load_world().
static func prepare_world() -> void:
	ItemsSystem.ensure(Sim.world)
