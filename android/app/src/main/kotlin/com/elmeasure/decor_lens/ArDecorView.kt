package com.elmeasure.decor_lens

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.opengl.Matrix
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
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sin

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
 *  - tap: a tap on the camera view; selects the thing under it or places a new one
 *  - move / transform: drag a placed thing across the room, resize it, turn it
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
    private class Placed(val anchorNode: AnchorNode, val group: Node, val baseYaw: Float) {
        var kind: String = "ornament"
        var height: Float = 0.2f
        var userScale: Float = 1f
        var userYaw: Float = 0f
        var reaction: ValueAnimator? = null

        /** Picture boards that turn to face the viewer and resize with distance. */
        val boards = mutableListOf<Node>()
        var placeDistance: Float = 1.5f
    }

    private val placed = mutableMapOf<Int, Placed>()
    private val tagged = mutableMapOf<String, MutableList<Node>>()
    private var nextId = 1
    private var planeReported = false
    private var tapAction: Map<String, Any?>? = null
    private var disposed = false

    /** A ring on the surface under the middle of the view: where a tap on
     *  "Place here" will put things. */
    private var marker: ModelNode? = null
    private var markerFailed = false
    private var aimOk = false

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
            updateMarker()
            if (frame.camera.trackingState == TrackingState.TRACKING) {
                faceBoards(frame.camera.displayOrientedPose.translation)
            }
        },
    )

    init {
        root.addView(sceneView)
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
                "tap" -> {
                    handleTap(number(call.argument<Any>("x")), number(call.argument<Any>("y")))
                    result.success(null)
                }
                "move" -> {
                    val target = placed[call.argument<Int>("id")]
                    result.success(
                        target != null &&
                            moveTo(target, number(call.argument<Any>("x")), number(call.argument<Any>("y"))),
                    )
                }
                "transform" -> {
                    val target = placed[call.argument<Int>("id")]
                    if (target != null) {
                        val scale = number(call.argument<Any>("scale"), 1f).coerceIn(0.2f, 6f)
                        target.userScale = scale
                        target.group.scale = Scale(scale)
                        target.userYaw = number(call.argument<Any>("yaw"))
                        target.reaction?.cancel()
                        target.group.position = Position(0f, 0f, 0f)
                        target.group.rotation = Rotation(y = target.baseYaw + target.userYaw)
                    }
                    result.success(target != null)
                }
                "react" -> {
                    placed[call.argument<Int>("id")]?.let { react(it) }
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
        val action = tapAction
        try {
            // A tap on something already placed selects it.
            if (action == null || action["kind"] != "scene") {
                val picked = pick(x, y)
                if (picked != null) {
                    notify("onSelected", mapOf("id" to picked))
                    return
                }
            }
            if (action == null) return
            val target = placeAt(x, y)
            if (target == null) {
                notify("onPlaced", mapOf("ok" to false, "kind" to action["kind"]))
                return
            }
            val id = nextId++
            placed[id] = target
            target.kind = action["kind"] as? String ?: "ornament"
            if (action["auto"] == true) {
                // Sized so the whole scene fits the view from where the user stands.
                target.userScale = (target.placeDistance * 0.6f).coerceIn(0.3f, 3f)
                target.group.scale = Scale(target.userScale)
            }
            target.height = number(action["height"], 0.2f)
            @Suppress("UNCHECKED_CAST")
            val items = action["items"] as? List<Map<String, Any?>> ?: emptyList()
            addItems(target, items, null)
            if (action["once"] == true) tapAction = null
            notify(
                "onPlaced",
                mapOf(
                    "ok" to true,
                    "id" to id,
                    "kind" to action["kind"],
                    "scale" to target.userScale.toDouble(),
                ),
            )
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
        return Placed(anchorNode, group, yaw).also {
            it.placeDistance = hypot(
                hypot(eye[0] - spot[0], eye[1] - spot[1]),
                eye[2] - spot[2],
            ).coerceAtLeast(0.3f)
        }
    }

    /**
     * Every frame: turn each picture board to face the viewer, and resize it
     * with distance so it stays readable from afar without filling the view
     * up close.
     */
    private fun faceBoards(eye: FloatArray) {
        for (target in placed.values) {
            if (target.boards.isEmpty()) continue
            try {
                val groupYaw = target.group.rotation.y
                for (board in target.boards) {
                    val at = board.worldPosition
                    val dx = eye[0] - at.x
                    val dz = eye[2] - at.z
                    val worldYaw = Math.toDegrees(atan2(dx.toDouble(), dz.toDouble())).toFloat()
                    board.rotation = Rotation(y = worldYaw - groupYaw)
                    val distance = hypot(hypot(dx, eye[1] - at.y), dz)
                    val ratio = (distance / target.placeDistance).coerceIn(0.45f, 3f)
                    board.scale = Scale(Math.pow(ratio.toDouble(), 0.75).toFloat())
                }
            } catch (e: Exception) {
                Log.w(tag, "board update failed", e)
            }
        }
    }

    /** Moves the placement ring to the surface under the middle of the view. */
    private fun updateMarker() {
        val action = tapAction
        val frame = sceneView.frame
        var spot: FloatArray? = null
        if (action != null && frame != null &&
            frame.camera.trackingState == TrackingState.TRACKING
        ) {
            try {
                spot = frame.hitTest(sceneView.width / 2f, sceneView.height / 2f)
                    .firstOrNull { candidate ->
                        val trackable = candidate.trackable
                        trackable is Plane &&
                            trackable.trackingState == TrackingState.TRACKING &&
                            trackable.isPoseInPolygon(candidate.hitPose)
                    }?.hitPose?.translation
            } catch (e: Exception) {
                Log.w(tag, "aim failed", e)
            }
        }
        val ok = spot != null
        if (ok != aimOk) {
            aimOk = ok
            notify("onAim", ok)
        }
        if (spot == null || action == null || frame == null) {
            marker?.isVisible = false
            return
        }
        try {
            val node = marker ?: run {
                if (markerFailed) return
                val key = FlutterInjector.instance().flutterLoader()
                    .getLookupKeyForAsset("assets/models3d/marker.glb")
                ModelNode(modelInstance = sceneView.modelLoader.createModelInstance(key)).also {
                    it.isPositionEditable = false
                    it.isRotationEditable = false
                    it.isScaleEditable = false
                    sceneView.addChildNode(it)
                    marker = it
                }
            }
            // As wide as the thing about to be placed will stand tall.
            var size = number(action["height"], 0.2f)
            if (action["auto"] == true) {
                val eye = frame.camera.displayOrientedPose.translation
                val distance = hypot(hypot(eye[0] - spot[0], eye[1] - spot[1]), eye[2] - spot[2])
                size *= (distance * 0.6f).coerceIn(0.3f, 3f)
            }
            node.worldPosition = Position(spot[0], spot[1], spot[2])
            node.scale = Scale(size.coerceIn(0.12f, 2.5f) * 0.7f)
            node.isVisible = true
        } catch (e: Exception) {
            markerFailed = true
            Log.w(tag, "marker failed", e)
        }
    }

    /** A happy jump with a full turn, for when something is tapped. */
    private fun react(target: Placed) {
        target.reaction?.cancel()
        val jump = target.height * target.userScale * 0.45f
        val animator = ValueAnimator.ofFloat(0f, 1f)
        animator.duration = 900
        animator.addUpdateListener { animation ->
            if (disposed) return@addUpdateListener
            val f = animation.animatedValue as Float
            try {
                target.group.position = Position(0f, jump * sin(Math.PI * f).toFloat(), 0f)
                target.group.rotation =
                    Rotation(y = target.baseYaw + target.userYaw + 360f * f)
            } catch (e: Exception) {
                Log.w(tag, "reaction failed", e)
                animation.cancel()
            }
        }
        target.reaction = animator
        animator.start()
    }

    /** View-projection matrix of the AR camera for the current frame. */
    private fun viewProjection(): FloatArray? {
        val camera = sceneView.frame?.camera ?: return null
        if (camera.trackingState != TrackingState.TRACKING) return null
        val view = FloatArray(16)
        val projection = FloatArray(16)
        camera.getViewMatrix(view, 0)
        camera.getProjectionMatrix(projection, 0, 0.05f, 100f)
        val result = FloatArray(16)
        Matrix.multiplyMM(result, 0, projection, 0, view, 0)
        return result
    }

    /** The id of the placed thing drawn nearest to a screen point, if any is close. */
    private fun pick(x: Float, y: Float): Int? {
        val matrix = viewProjection() ?: return null
        val width = sceneView.width.toFloat()
        val height = sceneView.height.toFloat()
        var best: Int? = null
        var bestDistance = width * 0.14f
        for ((id, target) in placed) {
            if (target.kind == "scene" && placed.size > 1) continue
            val pose = target.anchorNode.anchor.pose
            val point = floatArrayOf(
                pose.tx(),
                pose.ty() + target.height * target.userScale * 0.5f,
                pose.tz(),
                1f,
            )
            val clip = FloatArray(4)
            Matrix.multiplyMV(clip, 0, matrix, 0, point, 0)
            if (clip[3] <= 0.01f) continue
            val sx = (clip[0] / clip[3] * 0.5f + 0.5f) * width
            val sy = (1f - (clip[1] / clip[3] * 0.5f + 0.5f)) * height
            val distance = hypot(sx - x, sy - y)
            if (distance < bestDistance) {
                bestDistance = distance
                best = id
            }
        }
        return best
    }

    /**
     * Slides a placed thing so it sits under a screen point, staying at its
     * own height (so it glides across the floor or table it stands on).
     */
    private fun moveTo(target: Placed, x: Float, y: Float): Boolean {
        val session = sceneView.session ?: return false
        val matrix = viewProjection() ?: return false
        val inverse = FloatArray(16)
        if (!Matrix.invertM(inverse, 0, matrix, 0)) return false
        val ndcX = x / max(sceneView.width, 1) * 2f - 1f
        val ndcY = 1f - y / max(sceneView.height, 1) * 2f
        val near = unproject(inverse, ndcX, ndcY, -1f)
        val far = unproject(inverse, ndcX, ndcY, 1f)
        val old = target.anchorNode.anchor
        val planeY = old.pose.ty()
        val dy = far[1] - near[1]
        var spot: FloatArray? = null
        if (abs(dy) > 1e-4f) {
            val t = (planeY - near[1]) / dy
            if (t > 0f) {
                val px = near[0] + (far[0] - near[0]) * t
                val pz = near[2] + (far[2] - near[2]) * t
                // Ignore points absurdly far away (finger near the horizon).
                if (hypot(px - near[0], pz - near[2]) < 8f) spot = floatArrayOf(px, planeY, pz)
            }
        }
        if (spot == null) return false
        val anchor = session.createAnchor(Pose.makeTranslation(spot[0], spot[1], spot[2]))
        target.anchorNode.anchor = anchor
        old.detach()
        return true
    }

    private fun unproject(inverse: FloatArray, x: Float, y: Float, z: Float): FloatArray {
        val out = FloatArray(4)
        Matrix.multiplyMV(out, 0, inverse, 0, floatArrayOf(x, y, z, 1f), 0)
        return floatArrayOf(out[0] / out[3], out[1] / out[3], out[2] / out[3])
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
                if (item["kind"] == "image") target.boards.add(node)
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
                placed.values.forEach { it.boards.remove(node) }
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
