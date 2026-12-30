"""Port shed end, from the top two rows of the provisional warehouse sheet.
R1: 9 m eaves, 11 m ridge, folded blue cladding over precast concrete.
R2: turned the eye camera to show the full gable, broke up the concrete
grade beam with form ties and fitted a threshold to the personnel door.
R3: broke the orange stripe around the caged light and added the door eyebrow.
R4: raised a drip lip over the louvre, bolted the flashings and softened
the pool around the entrance light. The undeveloped back meets the last bay.
"""
from w1_buildings import warehouse_end

PLAYER_VIEW = PLAYER_EYE = (-6.6,4.82,18)
PLAYER_LOOK = (3,4.7,0)
EYE_YAW = -156
EYE_HEIGHT = 4.35
EYE_DISTANCE = 1.43


def build():
    warehouse_end()
