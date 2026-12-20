using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.UI;

namespace Ro3.MacRuntime.UI
{
    /// <summary>
    /// Clears stray raycast blockers on fullscreen background layers and AVPro VideoScreen meshes,
    /// and hides VideoScreen meshes while no video texture is bound.
    /// </summary>
    public sealed class UiRaycastGuard
    {
        readonly HashSet<int> _loggedKeep = new HashSet<int>();

        public void FixBlockers()
        {
            try
            {
                int fixedCount = 0;
                foreach (var g in Resources.FindObjectsOfTypeAll<Graphic>())
                {
                    if (g == null || !g.gameObject.activeInHierarchy) continue;
                    string tn = g.GetType().Name;
                    string gn = g.gameObject.name;
                    var rt = g.rectTransform;
                    bool fullscreen = rt.rect.width >= 1500f && rt.rect.height >= 800f;
                    bool blocker = gn.Contains("VideoScreen")
                        || (fullscreen && (gn == "Bg" || gn.StartsWith("Bg_") || gn.EndsWith("_Bg") || gn.Contains("Background")
                            || (tn == "UIEmpty" && !IsInteractiveUiEmpty(g.gameObject, gn))));

                    if (blocker && g.raycastTarget)
                    {
                        g.raycastTarget = false;
                        fixedCount++;
                        RuntimeLog.Info("raycast off " + tn + " go=" + RuntimeConfig.GoPath(g.gameObject) + " rect=" + rt.rect);
                    }
                    else if (fullscreen && g.raycastTarget && RuntimeConfig.DiagEnabled && _loggedKeep.Add(g.GetInstanceID()))
                    {
                        RuntimeLog.Info("big raycast (kept) " + tn + " go=" + RuntimeConfig.GoPath(g.gameObject) + " rect=" + rt.rect + " depth=" + g.depth);
                    }
                }

                foreach (var r in Resources.FindObjectsOfTypeAll<Renderer>())
                {
                    if (r == null || !r.gameObject.name.Contains("VideoScreen")) continue;
                    var col = r.GetComponent<Collider>();
                    if (col != null && col.enabled)
                    {
                        col.enabled = false;
                        fixedCount++;
                        RuntimeLog.Info("VideoScreen collider off go=" + RuntimeConfig.GoPath(r.gameObject));
                    }

                    var mat = r.sharedMaterial;
                    Texture tex = null;
                    try { if (mat != null && mat.HasProperty("_MainTex")) tex = mat.GetTexture("_MainTex"); } catch { }
                    if (r.enabled && tex == null)
                    {
                        r.enabled = false;
                        fixedCount++;
                        RuntimeLog.Info("VideoScreen renderer hidden (no video texture) go=" + RuntimeConfig.GoPath(r.gameObject)
                            + " mat=" + (mat == null ? "null" : mat.name + "/" + (mat.shader == null ? "?" : mat.shader.name)));
                    }
                    else if (!r.enabled && tex != null)
                    {
                        r.enabled = true;
                        RuntimeLog.Info("VideoScreen renderer shown (texture=" + tex.name + ") go=" + RuntimeConfig.GoPath(r.gameObject));
                    }
                }

                if (fixedCount > 0) RuntimeLog.Info("raycast blockers fixed=" + fixedCount);
            }
            catch (Exception ex)
            {
                RuntimeLog.Error("raycast " + ex);
            }
        }

        static bool IsInteractiveUiEmpty(GameObject go, string name)
        {
            if (name.IndexOf("Swipe", StringComparison.OrdinalIgnoreCase) >= 0
                || name.IndexOf("Drag", StringComparison.OrdinalIgnoreCase) >= 0
                || name.IndexOf("Btn", StringComparison.OrdinalIgnoreCase) >= 0
                || name.IndexOf("Button", StringComparison.OrdinalIgnoreCase) >= 0
                || name.IndexOf("Close", StringComparison.OrdinalIgnoreCase) >= 0
                || name.IndexOf("Click", StringComparison.OrdinalIgnoreCase) >= 0
                || name.IndexOf("Input", StringComparison.OrdinalIgnoreCase) >= 0)
            {
                return true;
            }
            return go.GetComponent<Selectable>() != null
                || go.GetComponent<EventTrigger>() != null
                || go.GetComponent<IPointerClickHandler>() != null
                || go.GetComponent<IDragHandler>() != null
                || go.GetComponent<IBeginDragHandler>() != null;
        }
    }
}
