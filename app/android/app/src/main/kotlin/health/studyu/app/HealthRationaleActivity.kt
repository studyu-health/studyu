package health.studyu.app

import android.app.Activity
import android.app.AlertDialog
import android.os.Bundle

class HealthRationaleActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        AlertDialog.Builder(this)
            .setTitle("StudyU")
            .setMessage("StudyU reads the steps, heart rate or sleep stages that you allow for your study. It imports available measurements from your study start, including in the background. Results are sent to the study server. See your study consent for data use and retention. You can revoke access in Health Connect.")
            .setPositiveButton(android.R.string.ok, null)
            .setOnDismissListener { finish() }
            .show()
    }
}
