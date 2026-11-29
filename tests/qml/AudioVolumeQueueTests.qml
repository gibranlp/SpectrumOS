import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "../../configs/spectrum-shell" as Shell
Scope {
 id:root
 property var receipts:[]
 property int errors:0
 Shell.AudioVolumeManager { id:manager;program:Quickshell.env("SPECTRUM_AUDIO_TEST_COMMAND");onFailed:root.errors++ }
 Process { id:reader;command:["cat",Quickshell.env("SPECTRUM_AUDIO_TEST_LOG")];stdout:StdioCollector {onStreamFinished:root.receipts=text.trim().split("\n").filter(Boolean).map(line=>JSON.parse(line))} }
 TestCase {
  name:"VolumeQueue"
  when:true
  onCompletedChanged:if(completed){console.log("Volume queue:",qtest_results.passCount,"passed",qtest_results.failCount,"failed");Qt.quit();}
  function test_last_value_survives_busy_backend() {
   manager.setVolume("sink","output",10);
   wait(40);
   for(let value=11;value<=83;value++)manager.setVolume("sink","output",value);
   manager.setVolume("source","microphone",37);
   for(let value=-100;value<=62;value++)manager.setBalance("sink","output",value);
   manager.setBalance("source","microphone",-24);
   tryCompare(manager,"busy",false,3000);
   reader.running=true;tryVerify(()=>root.receipts.length>=2,3000);
   const sinks=root.receipts.filter(args=>args[1]==="sink" && args[3]==="volume");
   const sources=root.receipts.filter(args=>args[1]==="source" && args[3]==="volume");
   compare(sinks[sinks.length-1],["audio-level","sink","output","volume","83"]);
   compare(sources[sources.length-1],["audio-level","source","microphone","volume","37"]);
   const outputBalances=root.receipts.filter(args=>args[1]==="sink" && args[3]==="balance");
   const inputBalances=root.receipts.filter(args=>args[1]==="source" && args[3]==="balance");
   compare(outputBalances[outputBalances.length-1],["audio-level","sink","output","balance","62"]);
   compare(inputBalances[inputBalances.length-1],["audio-level","source","microphone","balance","-24"]);
   verify(root.receipts.length<=6);
   compare(root.errors,0);
  }
 }
}
