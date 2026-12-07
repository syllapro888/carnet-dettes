"""Configure le projet Android généré par `flutter create` :
signature FIXE (signing/release.keystore) et identifiant de l'application.

Sans cela, chaque construction sur GitHub était signée avec une clé
aléatoire et Android refusait d'installer les mises à jour.
"""
import pathlib
import re
import sys

APP_ID = 'com.carnetdettes.carnetdettes2'

app = pathlib.Path('android/app')
kts = app / 'build.gradle.kts'
groovy = app / 'build.gradle'
path = kts if kts.exists() else groovy
s = path.read_text()

if kts.exists():
    block = '''
    signingConfigs {
        create("fixe") {
            storeFile = rootProject.file("../signing/release.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }
'''
    s = re.sub(r'applicationId\s*=\s*"[^"]*"', f'applicationId = "{APP_ID}"', s)
    s = re.sub(r'signingConfigs\.getByName\("debug"\)', 'signingConfigs.getByName("fixe")', s)
else:
    block = '''
    signingConfigs {
        fixe {
            storeFile rootProject.file("../signing/release.keystore")
            storePassword "android"
            keyAlias "androiddebugkey"
            keyPassword "android"
        }
    }
'''
    s = re.sub(r'applicationId\s*=?\s*"[^"]*"', f'applicationId = "{APP_ID}"', s)
    s = s.replace('signingConfigs.debug', 'signingConfigs.fixe')

if 'create("fixe")' not in s and 'fixe {' not in s:
    s = re.sub(r'(\nandroid\s*\{\n)', r'\1' + block.replace('\\', '\\\\'), s, count=1)

if 'fixe' not in s or APP_ID not in s:
    sys.exit('Impossible de configurer la signature dans ' + str(path))
# release ET debug doivent utiliser la clé fixe
if '"debug")' in s.split('buildTypes')[-1]:
    sys.exit('La version release utilise encore la clé debug')
path.write_text(s)
print(path.read_text())
