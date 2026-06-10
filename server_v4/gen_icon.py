import base64
import os

# Minimal 1x1 transparent ICO file in base64
ico_b64 = b'AAABAAEAAQEAAAEAIAAwAAAAFgAAACgAAAABAAAAAgAAAAEAIAAAAAAACAAAABMLAAATCwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'

with open('icon.ico', 'wb') as f:
    f.write(base64.b64decode(ico_b64))

print("icon.ico created successfully")
