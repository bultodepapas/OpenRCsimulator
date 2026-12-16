"""Attached pitch and yaw damping in the aircraft contract's moment frame."""


def rate_moments_at_arp(*, cmq_cg, cnr_cg, clq, cyr, cg_aft_of_arp, chord, span):
    """Undo Aero's ARP-to-CG force transfer at zero incidence and sideslip.

    Positions are aft-positive metres. Rate forces are lift (+up) and side
    force (+right). The CG-to-tail arm still sets the local incidence rate.
    """
    return (cmq_cg - clq * cg_aft_of_arp / chord,
            cnr_cg - cyr * cg_aft_of_arp / span)
