Code and data for "An Object-Based Framework for Recognizing Aging Pond from Four Decades of Landsat and Sentinel-2 Observations"

------------------

Our flow of production:

1. run step0_gee_phase\download_gee_data.js in GEE using pond data of a study area, get some .csv files containing water index trajectories.

2. run matlab\step1_generate_segments_v2_run.m and get .csv samples and corresponding water index trajectory pictures.

3. sample annotation: move .csv files to different folders according to category of samples.

4. run matlab\step2_train_RF_model_v2_run.m to train a model.

5. run matlab\step3_predict_with_RF_v4_run.m using all data and the model, get water probability.

6. run matlab\step4_judge_and_plot_v3_run.m and get the final construction time result.

------------------

The file construction_time_category.zip is our construction time product.
