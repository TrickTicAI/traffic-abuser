"""Empty shell in the 70-degree burst pose. Floor stays on the vehicle."""
from models import w2_shell_container as model
import w2_burst as burst

PLAYER_EYE, PLAYER_LOOK = model.PLAYER_EYE, (0,.6,0)
EYE_YAW, EYE_HEIGHT, EYE_DISTANCE = 142, 5.2, 1.1
review_context = model.review_context


def build():
    burst.open_shell(model.build)
