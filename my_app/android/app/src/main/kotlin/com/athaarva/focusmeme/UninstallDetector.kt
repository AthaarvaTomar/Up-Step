package com.athaarva.focusmeme

import android.view.accessibility.AccessibilityNodeInfo
import java.util.Locale

/**
 * Detects whether the foreground window is a system uninstall confirmation
 * dialog for FocusMeme (M8).
 *
 * Privacy guarantee (PRD section 4.5):
 * - Window content is inspected ONLY when [pkg] is a known package installer
 *   or an active launcher (for launcher uninstall sheets).
 * - Inspected text is checked purely in memory and never stored, logged, or sent.
 */
object UninstallDetector {
    private val KNOWN_INSTALLER_PACKAGES = setOf(
        "com.android.packageinstaller",
        "com.google.android.packageinstaller",
        "com.samsung.android.packageinstaller",
        "com.miui.packageinstaller",
        "com.oplus.packageinstaller",
        "com.coloros.packageinstaller",
        "com.android.settings",
    )

    private val UNINSTALL_KEYWORDS = listOf(
        "uninstall",
        "remove app",
        "delete app",
    )

    private const val MAX_INSPECTED_NODES = 80

    fun isInstallerOrLauncher(pkg: String, launcherPackages: Set<String>): Boolean {
        return KNOWN_INSTALLER_PACKAGES.contains(pkg) || launcherPackages.contains(pkg)
    }

    fun isUninstallDialogForApp(
        pkg: String,
        rootNode: AccessibilityNodeInfo?,
        appLabel: String,
        ownPackageName: String,
        launcherPackages: Set<String>,
    ): Boolean {
        if (!isInstallerOrLauncher(pkg, launcherPackages)) {
            return false
        }
        if (rootNode == null) {
            return false
        }

        val normalizedLabel = appLabel.trim().lowercase(Locale.US)
        val normalizedPkg = ownPackageName.trim().lowercase(Locale.US)

        var hasUninstallKeyword = false
        var mentionsOwnApp = false
        var visited = 0

        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(rootNode)

        while (queue.isNotEmpty() && visited < MAX_INSPECTED_NODES) {
            val node = queue.removeFirst()
            visited++

            val text = node.text?.toString()?.lowercase(Locale.US).orEmpty()
            val desc = node.contentDescription?.toString()?.lowercase(Locale.US).orEmpty()

            if (text.isNotEmpty() || desc.isNotEmpty()) {
                if (!hasUninstallKeyword &&
                    UNINSTALL_KEYWORDS.any { kw -> text.contains(kw) || desc.contains(kw) }
                ) {
                    hasUninstallKeyword = true
                }
                if (!mentionsOwnApp &&
                    ((normalizedLabel.isNotEmpty() &&
                        (text.contains(normalizedLabel) || desc.contains(normalizedLabel))) ||
                        (normalizedPkg.isNotEmpty() &&
                            (text.contains(normalizedPkg) || desc.contains(normalizedPkg))))
                ) {
                    mentionsOwnApp = true
                }
                if (hasUninstallKeyword && mentionsOwnApp) {
                    recycleQueued(queue)
                    return true
                }
            }

            for (i in 0 until node.childCount) {
                val child = node.getChild(i) ?: continue
                queue.add(child)
            }

            if (node !== rootNode) {
                @Suppress("DEPRECATION")
                node.recycle()
            }
        }

        recycleQueued(queue)
        return false
    }

    private fun recycleQueued(queue: ArrayDeque<AccessibilityNodeInfo>) {
        while (queue.isNotEmpty()) {
            val leftover = queue.removeFirst()
            @Suppress("DEPRECATION")
            leftover.recycle()
        }
    }
}
