import { createApp } from 'vue'
import { createPinia } from 'pinia'
import { createRouter, createWebHistory } from 'vue-router'
import { ElAlert, ElButton } from 'element-plus'
import 'element-plus/es/components/alert/style/css'
import 'element-plus/es/components/button/style/css'
import App from './App.vue'
import './style.css'

const router = createRouter({
  history: createWebHistory(),
  routes: [
    {path: '/', redirect: '/equipment/HWM-01'},
    {path: '/equipment/:code', name: 'equipment', component: () => import('./views/EquipmentView.vue'), props: true},
    {path: '/equipment/:code/inspections/new', name: 'inspection', component: () => import('./views/InspectionView.vue'), props: true},
    {path: '/equipment/:code/history', name: 'history', component: () => import('./views/HistoryView.vue'), props: true},
    {path: '/equipment/:code/field/inspection', name: 'fieldInspection', component: () => import('./views/InspectionView.vue'),
      props: route => ({code: String(route.params.code), fieldMode: true})},
    {path: '/equipment/:code/current-defect', name: 'currentDefect', component: () => import('./views/DefectEntry.vue'), props: true},
    {path: '/equipment/:code/field/repair', name: 'fieldEntry', component: () => import('./views/DefectEntry.vue'),
      props: route => ({code: String(route.params.code), fieldMode: true})},
    {path: '/defects/:id/field', name: 'fieldRepair', component: () => import('./views/DefectView.vue'),
      props: route => ({id: String(route.params.id), fieldMode: true})},
    {path: '/defects/:id', name: 'defect', component: () => import('./views/DefectView.vue'), props: true},
    {path: '/:pathMatch(.*)*', redirect: '/equipment/HWM-01'},
  ],
  scrollBehavior: () => ({top: 0}),
})

createApp(App)
  .use(createPinia()).use(router)
  .component('ElAlert', ElAlert).component('ElButton', ElButton)
  .mount('#app')
