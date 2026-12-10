package com.elmeasure.decor_lens

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.PixelCopy
import android.view.View
import android.widget.FrameLayout
import androidx.lifecycle.Lifecycle
import com.google.ar.core.Config
import com.google.ar.core.Plane
import com.google.ar.core.Point
import com.google.ar.core.Pose
import com.google.ar.core.TrackingState
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import io.github.sceneview.ar.ARSceneView
import io.github.sceneview.ar.node.AnchorNode
import io.github.sceneview.math.Direction
import io.github.sceneview.math.Position
import io.github.sceneview.math.Rotation
import io.github.sceneview.math.Scale
import io.github.sceneview.math.Size
import io.github.sceneview.node.ImageNode
import io.github.sceneview.node.ModelNode
import io.github.sceneview.node.Node
import java.io.ByteArrayOutputStream
import kotlin.math.atan2

class ArDecorViewFactory(
    private val messenger: BinaryMessenger,
    private val lifecycle: Lifecycle,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        ArDecorView(context, lifecycle, messenger, viewId)
}

/**
 * The 3D AR camera view: ARCore tracks the room and finds surfaces, and
 * SceneView draws 3D models and picture boards anchored to real positions.
 *
 * Flutter drives it over a method channel:
 *  - setTapAction: what the next tap on the camera view should place
 *  - addItems / removeTag: add things to, or remove them from, a placed anchor
 *  - remove / clear: take anchors away
 *  - snapshot: a PNG of the camera view with the 3D content
 */
class ArDecorView(
    context: Context,
    lifecycle: Lifecycle,
    messenger: BinaryMessenger,
    id: Int,
) : PlatformView {
    private val tag = "ArDecorView"
    private val root = FrameLayout(context)
    private val channel = MethodChannel(messenger, "decor_lens/ar_view_$id")
    private val mainHandler = Handler(Looper.getMainLooper())

    /** An anchor in the room plus a group turned to face where the user stood. */
    private class Placed(val anchorNode: AnchorNode, val group: Node)

    private val placed = mutableMapOf<Int, Placed>()
    private val tagged = mutableMapOf<String, MutableList<Node>>()
    private var nextId = 1
    private var planeReported = false
    private var tapAction: Map<String, Any?>? = null
    private var disposed = false

    private val sceneView: ARSceneView = ARSceneView(
        context = context,
        sharedLifecycle = lifecycle,
        sessionConfiguration = { _, config ->
            config.depthMode = Config.DepthMode.DISABLED
            config.instantPlacementMode = Config.InstantPlacementMode.DISABLED
            config.lightEstimationMode = Config.LightEstimationMode.ENVIRONMENTAL_HDR
            config.focusMode = Config.FocusMode.AUTO
            config.planeFindingMode = Config.PlaneFindingMode.HORIZONTAL_AND_VERTICAL
        },
        onSessionFailed = { exception ->
            notify("onError", exception.message ?: exception.javaClass.simpleName)
        },
        onSessionUpdated = { _, frame ->
            if (!planeReported) {
                val tracking = frame.getUpdatedTrackables(Plane::class.java)
                    .any { it.trackingState == TrackingState.TRACKING }
                if (tracking) {
                    planeReported = true
                    notify("onPlane", null)
                }
            }
        },
    )

    init {
        root.addView(sceneView)
        sceneView.setOnGestureListener(
            onSingleTapConfirmed = { event, _ -> handleTap(event.x, event.y) },
        )
        channel.setMethodCallHandler { call, result -> onMethodCall(call, result) }
    }

    override fun getView(): View = root

    override fun dispose() {
        if (disposed) return
        disposed = true
        channel.setMethodCallHandler(null)
        try {
            sceneView.destroy()
        } catch (e: Exception) {
            Log.w(tag, "destroy failed", e)
        }
    }

    private fun notify(method: String, arguments: Any?) {
        mainHandler.post {
            if (!disposed) channel.invokeMethod(method, arguments)
        }
    }

    @Suppress("UNCHECKED_CAST")
    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "setTapAction" -> {
                    tapAction = call.arguments as? Map<String, Any?>
                    result.success(null)
                }
                "addItems" -> {
                    val target = placed[call.argument<Int>("id")]
                    val items = call.argument<List<Map<String, Any?>>>("items")
                    if (target == null || items == null) {
                        result.success(false)
                    } else {
                        addItems(target, items, call.argument<String>("tag"))
                        result.success(true)
                    }
                }
                "removeTag" -> {
                    removeTag(call.argument<String>("tag") ?: "")
                    result.success(null)
                }
                "remove" -> {
                    placed.remove(call.argument<Int>("id"))?.let { destroy(it) }
                    result.success(null)
                }
                "clear" -> {
                    placed.values.toList().forEach { destroy(it) }
                    placed.clear()
                    tagged.clear()
                    result.success(null)
                }
                "showPlanes" -> {
                    val show = call.arguments as? Boolean ?: true
                    sceneView.planeRenderer.isVisible = show
                    result.success(null)
                }
                "snapshot" -> snapshot(result)
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            Log.e(tag, "${call.method} failed", e)
            result.error("AR_ERROR", e.message, null)
        }
    }

    private fun handleTap(x: Float, y: Float) {
        val action = tapAction ?: return
        try {
            val target = placeAt(x, y)
            if (target == null) {
                notify("onPlaced", mapOf("ok" to false, "kind" to action["kind"]))
                return
            }
            val id = nextId++
            placed[id] = target
            @Suppress("UNCHECKED_CAST")
            val items = action["items"] as? List<Map<String, Any?>> ?: emptyList()
            addItems(target, items, null)
            if (action["once"] == true) tapAction = null
            notify("onPlaced", mapOf("ok" to true, "id" to id, "kind" to action["kind"]))
        } catch (e: Exception) {
            Log.e(tag, "tap failed", e)
            notify("onError", e.message ?: "Could not place that here.")
        }
    }

    /**
     * Anchors a spot in the room under the tapped screen point: on a detected
     * surface if there is one, otherwise one metre in front of the camera.
     */
    private fun placeAt(x: Float, y: Float): Placed? {
        val frame = sceneView.frame ?: return null
        val session = sceneView.session ?: return null
        val camera = frame.camera
        if (camera.trackingState != TrackingState.TRACKING) return null

        val hit = frame.hitTest(x, y).firstOrNull { candidate ->
            val trackable = candidate.trackable
            (trackable is Plane &&
                trackable.trackingState == TrackingState.TRACKING &&
                trackable.isPoseInPolygon(candidate.hitPose)) ||
                trackable is Point
        }
        val cameraPose = camera.displayOrientedPose
        val spot: FloatArray = hit?.hitPose?.translation
            ?: cameraPose.compose(Pose.makeTranslation(0f, -0.25f, -1f)).translation

        // The anchor keeps the room's own axes (y is up). The group is turned
        // so that its +z axis points back at where the user is standing, which
        // makes "left", "right" and "in front" mean what the user expects.
        val anchor = session.createAnchor(Pose.makeTranslation(spot[0], spot[1], spot[2]))
        val anchorNode = AnchorNode(sceneView.engine, anchor)
        anchorNode.isPositionEditable = false
        val eye = cameraPose.translation
        val yaw = Math.toDegrees(
            atan2((eye[0] - spot[0]).toDouble(), (eye[2] - spot[2]).toDouble()),
        ).toFloat()
        val group = Node(sceneView.engine)
        group.rotation = Rotation(y = yaw)
        anchorNode.addChildNode(group)
        sceneView.addChildNode(anchorNode)
        return Placed(anchorNode, group)
    }

    private fun addItems(target: Placed, items: List<Map<String, Any?>>, tagName: String?) {
        for (item in items) {
            try {
                val node = buildNode(item) ?: continue
                node.position = Position(
                    number(item["x"]),
                    number(item["y"]),
                    number(item["z"]),
                )
                target.group.addChildNode(node)
                if (tagName != null) tagged.getOrPut(tagName) { mutableListOf() }.add(node)
            } catch (e: Exception) {
                Log.e(tag, "item failed: ${item["asset"] ?: item["kind"]}", e)
            }
        }
    }

    private fun buildNode(item: Map<String, Any?>): Node? =
        when (item["kind"]) {
            "model" -> {
                val asset = item["asset"] as? String ?: return null
                val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(asset)
                val instance = sceneView.modelLoader.createModelInstance(key)
                ModelNode(modelInstance = instance).apply {
                    scale = Scale(number(item["size"], 1f))
                    isPositionEditable = false
                    isRotationEditable = false
                    isScaleEditable = false
                }
            }
            "image" -> {
                val bytes = item["png"] as? ByteArray ?: return null
                val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return null
                val width = number(item["width"], 0.3f)
                val height = width * bitmap.height / bitmap.width
                // An upright board facing the user.
                ImageNode(
                    materialLoader = sceneView.materialLoader,
                    bitmap = bitmap,
                    size = Size(width, height, 0f),
                    normal = Direction(z = 1f),
                )
            }
            else -> null
        }

    private fun number(value: Any?, fallback: Float = 0f): Float =
        (value as? Number)?.toFloat() ?: fallback

    private fun removeTag(tagName: String) {
        tagged.remove(tagName)?.forEach { node ->
            try {
                node.parent?.removeChildNode(node)
                node.destroy()
            } catch (e: Exception) {
                Log.w(tag, "remove failed", e)
            }
        }
    }

    private fun destroy(target: Placed) {
        try {
            sceneView.removeChildNode(target.anchorNode)
            target.anchorNode.destroy()
        } catch (e: Exception) {
            Log.w(tag, "destroy anchor failed", e)
        }
    }

    private fun snapshot(result: MethodChannel.Result) {
        if (sceneView.width <= 0 || sceneView.height <= 0) {
            result.error("SNAPSHOT_ERROR", "The camera view is not ready yet.", null)
            return
        }
        val bitmap = Bitmap.createBitmap(sceneView.width, sceneView.height, Bitmap.Config.ARGB_8888)
        PixelCopy.request(
            sceneView,
            bitmap,
            { status ->
                if (status == PixelCopy.SUCCESS) {
                    val stream = ByteArrayOutputStream()
                    bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
                    result.success(stream.toByteArray())
                } else {
                    result.error("SNAPSHOT_ERROR", "The photo could not be captured.", null)
                }
            },
            mainHandler,
        )
    }
}
