import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root

  visible: false
  width: 0
  height: 0
  implicitWidth: 0
  implicitHeight: 0

  property string _cpu: ""
  property string _gpu: ""
  property string _ram: ""
  property string _kernel: ""
  property string _age: ""

  readonly property string cpu: root._cpu
  readonly property string gpu: root._gpu
  readonly property string ram: root._ram
  readonly property string kernel: root._kernel
  readonly property string age: root._age

  Component.onCompleted: {
    systemProcess.running = true;
    ageProcess.running = true;
  }

  Process {
    id: systemProcess
    running: false
    command: ["fastfetch", "--config", "none", "--structure", "CPU:GPU:Memory:Kernel", "--format", "json"]

    onExited: function (exitCode) {
      root._cpu = "";
      root._gpu = "";
      root._ram = "";
      root._kernel = "";
      if (exitCode !== 0)
        return;

      let modules;
      try {
        modules = JSON.parse(stdout.text);
      } catch (e) {
        return;
      }
      if (!Array.isArray(modules))
        return;

      const findModule = type => modules.find(entry => entry && typeof entry.type === "string" && entry.type.toLowerCase() === type.toLowerCase());

      const cpu = findModule("CPU");
      if (cpu && cpu.result) {
        root._cpu = String(cpu.result.cpu || cpu.result.name || "");
      }

      const gpu = findModule("GPU");
      if (gpu && Array.isArray(gpu.result)) {
        root._gpu = gpu.result.map(item => item && item.name).filter(Boolean).join(", ");
      }

      const memory = findModule("Memory");
      if (memory && memory.result) {
        const total = Number(memory.result.total);
        if (Number.isFinite(total) && total > 0) {
          root._ram = (total / 1073741824).toFixed(1) + " GiB";
        }
      }

      const kernel = findModule("Kernel");
      if (kernel && kernel.result) {
        root._kernel = String(kernel.result.release || "");
      }
    }

    stdout: StdioCollector {}
    stderr: StdioCollector {}
  }

  Process {
    id: ageProcess
    running: false
    command: ["stat", "-c", "%W", "/etc/machine-id"]

    onExited: function (exitCode) {
      root._age = "";
      if (exitCode !== 0)
        return;

      const birth = Number(stdout.text.trim());
      if (!Number.isFinite(birth) || birth <= 0)
        return;

      const elapsedSeconds = Date.now() / 1000 - birth;
      const days = Math.floor(elapsedSeconds / 86400);
      if (days < 0)
        return;

      root._age = String(days);
    }

    stdout: StdioCollector {}
    stderr: StdioCollector {}
  }
}
