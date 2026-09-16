import AppKit
import Common

struct SummonWorkspaceCommand: Command {
    let args: SummonWorkspaceCmdArgs
    /*conforms*/ let shouldResetClosedWindowsCache = true

    func run(_ env: CmdEnv, _ io: CmdIo) -> BinaryExitCode {
        let workspace = Workspace.get(byName: args.target.val.raw)
        let monitor = focus.workspace.workspaceMonitor
        if monitor.activeWorkspace == workspace {
            return switch args.failIfNoop {
                case true: .fail
                case false:
                    .succ(io.err("Workspace '\(workspace.name)' is already visible on the focused monitor. Tip: use --fail-if-noop to exit with non-zero code"))
            }
        }
        let prevMonitor = workspace.isVisible ? workspace.workspaceMonitor : nil
        // The workspace the focused monitor is about to give up. Captured before
        // setActiveWorkspace, which is what displaces it.
        let displacedWorkspace = monitor.activeWorkspace
        if monitor.setActiveWorkspace(workspace) {
            if let prevMonitor {
                // The summoned workspace was visible on another monitor, so that
                // monitor needs something to show. Hand it the workspace we just
                // displaced: the two monitors swap, which is what Xmonad does and
                // what the docs for this command already claim.
                //
                // Falling back to getStubWorkspace would leave that monitor on an
                // arbitrary empty workspace and orphan the displaced one.
                // setActiveWorkspace returns false when the swap is not allowed --
                // workspace-to-monitor-force-assignment pins the displaced
                // workspace to the focused monitor -- in which case there is no
                // legal swap and a stub is the only option.
                if !prevMonitor.setActiveWorkspace(displacedWorkspace) {
                    let stubWorkspace = getStubWorkspace(for: prevMonitor)
                    check(
                        prevMonitor.setActiveWorkspace(stubWorkspace),
                        "getStubWorkspace generated incompatible stub workspace (\(stubWorkspace)) for the monitor (\(prevMonitor)",
                    )
                }
            }
            return .from(bool: workspace.focusWorkspace())
        } else {
            return .fail(io.err("Can't move workspace '\(workspace.name)' to monitor '\(monitor.name)'. workspace-to-monitor-force-assignment doesn't allow it"))
        }
    }
}
