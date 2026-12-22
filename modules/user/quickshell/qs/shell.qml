import Quickshell
import Quickshell.Io
import qs.core
import qs.modules
import qs.overlays
import qs.panels
import qs.tabs

ShellRoot {
    // qs -c hcabel ipc call panels toggle left demo
    IpcHandler {
        target: "panels"

        function toggle(edge: string, name: string): void {
            PanelState.toggle(edge, name);
        }

        function close(edge: string): void {
            PanelState.close(edge);
        }

        function state(): string {
            return JSON.stringify(PanelState.state);
        }
    }

    // qs -c hcabel ipc call tabs toggle demo
    IpcHandler {
        target: "tabs"

        function toggle(name: string): void {
            TabState.toggle(name);
        }

        function close(name: string): void {
            TabState.close(name);
        }

        function state(): string {
            return JSON.stringify(TabState.opened);
        }
    }

    // qs -c hcabel ipc call env focusSlot 5
    //
    // Every call that can be refused returns a reason rather than failing
    // silently, since the caller is a keybind with nowhere to show an error.
    IpcHandler {
        target: "env"

        function focusSlot(slot: int): void {
            TaskEnv.focusSlot(slot);
        }

        function moveToSlot(slot: int): void {
            TaskEnv.moveToSlot(slot);
        }

        function focusEnv(dir: string): void {
            TaskEnv.focusEnv(dir);
        }

        function moveToEnv(dir: string): void {
            TaskEnv.moveToEnv(dir);
        }

        function create(cwd: string): string {
            return TaskEnv.create(cwd);
        }

        function terminal(): void {
            TaskEnv.terminal();
        }

        // Not "destroy": that is already a method on every QML object.
        function remove(): string {
            return TaskEnv.removeEnv(TaskEnv.currentEnv);
        }

        // The picker deletes whichever row is selected, which is not necessarily
        // the environment in front, so removal has to be addressable. The view
        // only moves when the environment being removed is the current one.
        function removeAt(env: int): string {
            return TaskEnv.removeEnv(env);
        }

        // -1 when the directory has no environment. Lets a caller outside the
        // shell ask the same question the picker asks before deciding whether
        // entering a worktree creates an environment or switches to one.
        function envForDir(cwd: string): int {
            return TaskEnv.envForDir(cwd);
        }

        function state(): string {
            return JSON.stringify(TaskEnv.state());
        }
    }

    // qs -c hcabel ipc call osd volume up
    IpcHandler {
        target: "osd"

        function volume(dir: string): void {
            if (dir === "mute")
                Audio.toggleMute();
            else
                Audio.nudge(dir === "up" ? 1 : -1);
        }

        function brightness(dir: string): void {
            Backlight.nudge(dir === "up" ? 1 : -1);
        }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: instance

            required property var modelData

            ExclusionZone {
                screen: instance.modelData

                insets: frame.reserved
            }

            Background {
                screen: instance.modelData

                insets: frame.insets
            }

            Toasts {
                screen: instance.modelData

                insets: frame.insets
            }

            // Whether a fullscreen window owns this screen, and the readout
            // that has to come from an overlay surface when one does: the
            // Frame, rail and Osd tab included, sits below it.
            Fullscreen {
                id: fullscreenState

                screen: instance.modelData
            }

            OsdOverlay {
                screen: instance.modelData

                fullscreen: fullscreenState.active
            }

            Frame {
                id: frame

                screen: instance.modelData

                barRight: [
                    Performance {},
                    Battery {},
                    BluetoothButton {},
                    Volume {},
                    Clock {},
                    PowerButton {}
                ]

                barLeft: [
                    Credit {},
                    EnvStrip {}
                ]

                barCenter: Workspaces {
                    screen: instance.modelData
                }

                panels: [
                    DemoPanel {},
                    NotificationCentre {},
                    BluetoothPanel {},
                    PowerModePanel {},
                    EnvPickerPanel {}
                ]

                tabs: [
                    AppLauncher {},
                    Power {},
                    Osd {}
                ]
            }
        }
    }
}
