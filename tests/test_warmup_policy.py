"""The in-play shader warm-up starts once per boot, only when the record is not complete (regression for CA1)."""
from pathlib import Path
import os,shlex,subprocess,sys,tempfile,unittest
ROOT=Path(__file__).resolve().parents[1]
class WarmupPolicy(unittest.TestCase):
    @unittest.skipUnless(sys.platform=='linux','Production Linux/SDL warm-up')
    def run_with_env(self,env,*args,deck_vendor=False):
        cflags=shlex.split(subprocess.check_output(['pkg-config','--cflags','sdl3'],text=True))
        with tempfile.TemporaryDirectory(dir=Path.cwd()) as d:
            exe=Path(d)/'warmup-policy'
            # Compile the real rendering caller, not a second interpretation of its boolean/progress API.
            device=(ROOT/'runtime/nvn/vulkan/device.c').read_text()
            start=device.index('static uint64_t pso_wait(void)')
            end=device.index('\n}\n',start)+3
            case=Path(d)/'warmup-policy.c'
            case.write_text((ROOT/'tests/warmup_policy_test.c').read_text()+'\n'+device[start:end])
            dmi=Path(d)/'dmi'
            dmi.mkdir()
            (dmi/'sys_vendor').write_text('Valve\n' if deck_vendor else 'Generic PC\n')
            subprocess.run(['clang','-std=gnu11','-O0','-I',str(ROOT/'runtime'),*cflags,str(case),'-o',str(exe),'-lm','-lpthread'],check=True,timeout=60)
            subprocess.run([str(exe),*args],check=True,timeout=60,env={**env,'SAVAGEWIND_DMI_ROOT':str(dmi)})
    def test_default(self):
        self.run_with_env({'PATH':os.environ['PATH'],'HOME':str(ROOT)})
    def test_forced_wait(self):
        self.run_with_env({'PATH':os.environ['PATH'],'HOME':str(ROOT),'SAVAGEWIND_SHADER_WARMUP':'2'},deck_vendor=True)
    def test_automatic_deck_warmup_only_translates(self):
        self.run_with_env({'PATH':os.environ['PATH'],'HOME':str(ROOT),'SteamDeck':'1'},'--translations-only')
    def test_deck_without_steam_environment_only_translates(self):
        self.run_with_env({'PATH':os.environ['PATH'],'HOME':str(ROOT)},'--translations-only',deck_vendor=True)
