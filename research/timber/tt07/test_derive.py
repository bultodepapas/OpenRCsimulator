"""Independent geometric and source guards for the Timber authoring pipeline."""
import copy
import json
import math
import unittest
from derive_physics import derive, throw_degrees, HERE, _sequential_float_sum, blade_solidity
from sensitivity import summary


class TimberAuthoring(unittest.TestCase):
    def test_sequential_float_sum_preserves_frozen_balance_rounding(self):
        values = [1e16, 1.0, -1e16]
        self.assertEqual(_sequential_float_sum(values), 0.0)
        self.assertEqual(math.fsum(values), 1.0)
        model, _ = derive()
        self.assertEqual(model["inventory"][-1]["mass"]["value"], 0.24999999999999978)

    def test_hinge_circle(self):
        self.assertAlmostEqual(throw_degrees(100, .1), 60, places=12)
        self.assertAlmostEqual(throw_degrees(200, .1), 180, places=12)
        for displacement,radius in [(-1,.1),(201,.1),(1,0)]:
            with self.assertRaises(ValueError):throw_degrees(displacement,radius)

    def test_manual_balance_and_no_airframe_substitution(self):
        model,report=derive()
        self.assertEqual(model['id'],'turbo-lumber-evolution')
        self.assertAlmostEqual(sum(p['mass']['value'] for p in model['inventory']),2.19,places=12)
        self.assertAlmostEqual(report['cg'][0],.06,places=12)
        self.assertEqual(model['capabilities']['flaps'],'simulated')
        self.assertAlmostEqual(model['flaps']['max_angle_deg']['value'],36.636,places=3)
        self.assertAlmostEqual(model['flaps']['takeoff_angle_deg']['value'],20.692,places=3)
        self.assertIn('NOT measured hardware',model['inventory'][-1]['mass']['source'])
        for field in ['ct_table','cp_table']:
            self.assertEqual(model['propulsion']['propeller'][field]['kind'],'borrowed')
            self.assertIn('two-blade',model['propulsion']['propeller'][field]['source'])

    def test_static_equilibrium_and_estimate_changes(self):
        inputs=json.loads((HERE/'inputs.json').read_text(encoding='utf-8'))
        base=summary(inputs)
        self.assertTrue(0<base['static_current']<70)
        self.assertTrue(0<base['static_rpm']<11840)
        changed=copy.deepcopy(inputs);changed['estimates']['cp_scale']['value']=1.3
        loaded=summary(changed)
        self.assertLess(loaded['static_rpm'],base['static_rpm'])
        self.assertGreater(loaded['static_current'],base['static_current'])
        self.assertEqual(loaded['mass'],base['mass'])

    def test_wingtip_contacts_stay_on_forward_outer_skin(self):
        model,_=derive()
        left,right=model['crash_hull']['value'][:2]
        self.assertEqual(model['crash_hull_components'][:2],['left_wing_tip','right_wing_tip'])
        # R2 max-span landmarks are aft near 0.186 m; those must not silently replace leading contact probes.
        self.assertTrue(0 <= left[0] < .04 and 0 <= right[0] < .04)
        self.assertTrue(left[1] < -.75 and right[1] > .75)
        self.assertAlmostEqual(left[0],right[0],places=12)

    def test_fwu_33_34_terms_and_switches(self):
        model,_=derive()
        prop=model['propulsion']['propeller']
        self.assertAlmostEqual(blade_solidity(),0.0761079,places=6)
        self.assertEqual(prop['normal_force']['value'][0],[0.0,0.0])
        self.assertEqual(prop['normal_force']['value'][-1][0],0.85)
        self.assertEqual(prop['pfactor_moment']['kind'],'estimated')
        wake=prop['slipstream']
        self.assertEqual(wake['swirl_factor']['value'],0.0)
        self.assertEqual([p['surface'] for p in wake['pieces']],['vertical','horizontal','horizontal'])
        hub=wake['hub']['value']
        self.assertTrue(all(p['root']['value'][0]>hub[0] for p in wake['pieces']))
        self.assertAlmostEqual(sum(p['area']['value'] for p in wake['pieces'] if p['surface']=='horizontal'),model['aero']['surfaces']['horizontal']['area']['value'],places=12)
        self.assertEqual(model['aero']['surfaces']['horizontal']['elevator_camber_fraction']['value'],0.5)
        bare,_=derive(terms=(),camber=0)
        for key in ['normal_force','pfactor_moment','slipstream']:
            self.assertNotIn(key,bare['propulsion']['propeller'])
        self.assertNotIn('elevator_camber_fraction',bare['aero']['surfaces']['horizontal'])
        fleet,_=derive(swirl=0.6)
        self.assertEqual(fleet['propulsion']['propeller']['slipstream']['swirl_factor']['value'],0.6)


if __name__=='__main__':unittest.main()
