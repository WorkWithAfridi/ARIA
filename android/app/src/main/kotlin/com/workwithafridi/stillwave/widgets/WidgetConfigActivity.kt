package com.workwithafridi.stillwave.widgets

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.CheckBox
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.TextView
import com.workwithafridi.stillwave.R

/**
 * Per-widget settings. Opens when a widget is added and again from the launcher's
 * "reconfigure" action. Choices save as they change, so backing out keeps them and
 * the widget is still added (the result is OK from the start).
 */
class WidgetConfigActivity : Activity() {
    private var widgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The dialog has its own heading; the default title would just repeat the app name.
        requestWindowFeature(android.view.Window.FEATURE_NO_TITLE)
        widgetId = intent?.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))

        val provider = AppWidgetManager.getInstance(this).getAppWidgetInfo(widgetId)?.provider?.className
        val isStart = provider == StartWidgetReceiver::class.java.name
        val config = WidgetStore.config(this, widgetId)

        val dp = resources.displayMetrics.density
        fun px(value: Int) = (value * dp).toInt()
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(px(24), px(20), px(24), px(12))
        }
        root.addView(TextView(this).apply {
            setText(R.string.widget_config_title)
            textSize = 20f
            setPadding(0, 0, 0, px(12))
        })

        if (isStart) {
            root.addView(TextView(this).apply { setText(R.string.widget_config_source) })
            val group = RadioGroup(this)
            val sources = listOf(
                "home" to "For you",
                "liked" to "Liked songs",
                "downloads" to "Downloads",
                "playlists" to "Playlists",
            )
            for ((key, label) in sources) {
                group.addView(RadioButton(this).apply {
                    text = label
                    tag = key
                    id = android.view.View.generateViewId()
                    isChecked = key == config.source
                }, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
            }
            group.setOnCheckedChangeListener { radios, checked ->
                val key = radios.findViewById<RadioButton>(checked)?.tag as? String ?: return@setOnCheckedChangeListener
                save(WidgetStore.config(this, widgetId).copy(source = key))
            }
            root.addView(group)
        } else {
            root.addView(CheckBox(this).apply {
                setText(R.string.widget_config_artwork)
                isChecked = config.artworkColor
                setOnCheckedChangeListener { _, checked ->
                    save(WidgetStore.config(this@WidgetConfigActivity, widgetId).copy(artworkColor = checked))
                }
            })
        }

        root.addView(Button(this).apply {
            setText(R.string.widget_config_done)
            setOnClickListener { finish() }
        }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            gravity = Gravity.END
            topMargin = px(12)
        })
        setContentView(root)
        // A dialog wraps its content; give it a sensible width so labels do not break.
        val width = minOf((resources.displayMetrics.widthPixels * 0.9f).toInt(), px(360))
        window.setLayout(width, ViewGroup.LayoutParams.WRAP_CONTENT)
    }

    private fun save(config: WidgetConfig) {
        WidgetStore.setConfig(this, widgetId, config)
        WidgetUpdater.refresh(this)
    }
}
